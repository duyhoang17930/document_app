from __future__ import annotations

import os
import secrets
import shutil
import subprocess
import tempfile
import time
from pathlib import Path

from fastapi import FastAPI, File, Form, HTTPException, UploadFile
from fastapi.responses import Response

from .policy import conversion_command, safe_name

MAX_BYTES = int(os.getenv("CONVERSION_MAX_BYTES", str(50 * 1024 * 1024)))
TIMEOUT_SECONDS = int(os.getenv("CONVERSION_TIMEOUT_SECONDS", "90"))
WORK_ROOT = Path(os.getenv("CONVERSION_WORK_ROOT", "/tmp/document-app-conversion"))
RETENTION_SECONDS = 30 * 60

app = FastAPI(title="DocumentApp Conversion Service", docs_url=None, redoc_url=None)


def _remove_workspace(path: str) -> None:
    shutil.rmtree(path, ignore_errors=True)


def _sweep_old_workspaces() -> None:
    if not WORK_ROOT.exists():
        return
    for child in WORK_ROOT.iterdir():
        try:
            if time.time() - child.stat().st_mtime > RETENTION_SECONDS:
                _remove_workspace(str(child))
        except FileNotFoundError:
            continue


@app.on_event("startup")
def startup() -> None:
    WORK_ROOT.mkdir(parents=True, exist_ok=True)
    _sweep_old_workspaces()


@app.get("/healthz")
def healthz() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/v1/capabilities")
def capabilities() -> dict[str, object]:
    return {
        "source_formats": ["docx", "xlsx", "pptx"],
        "targets": ["pdf"],
        "max_bytes": MAX_BYTES,
        "timeout_seconds": TIMEOUT_SECONDS,
        "retention_seconds": 0,
    }


@app.post("/v1/convert")
async def convert(
    file: UploadFile = File(...),
    target: str = Form(...),
) -> Response:
    if target != "pdf":
        raise HTTPException(status_code=422, detail="Only PDF output is enabled.")

    source_suffix = Path(file.filename or "document").suffix.lower()
    if source_suffix not in {".docx", ".xlsx", ".pptx"}:
        raise HTTPException(status_code=415, detail="Unsupported source format.")

    job_id = secrets.token_urlsafe(18)
    WORK_ROOT.mkdir(parents=True, exist_ok=True)
    workspace = Path(tempfile.mkdtemp(prefix=f"job-{job_id}-", dir=WORK_ROOT))
    source_name = safe_name(file.filename or "document")
    source = workspace / source_name
    output = workspace / "output"
    output.mkdir()
    try:
        payload = await file.read(MAX_BYTES + 1)
        if len(payload) > MAX_BYTES:
            raise HTTPException(status_code=413, detail="Document exceeds size limit.")
        source.write_bytes(payload)
        completed = subprocess.run(
            conversion_command(source, output),
            check=False,
            capture_output=True,
            text=True,
            timeout=TIMEOUT_SECONDS,
        )
        # Do not include LibreOffice output in errors: it may contain document
        # paths or content-derived diagnostics.
        if completed.returncode != 0:
            raise HTTPException(status_code=422, detail="Document conversion failed.")
        converted = output / f"{source.stem}.pdf"
        if not converted.is_file():
            raise HTTPException(status_code=422, detail="Conversion produced no PDF.")
        return Response(
            content=converted.read_bytes(),
            media_type="application/pdf",
            headers={
                "X-Conversion-Job": job_id,
                "X-Conversion-Provenance": "self-hosted-libreoffice",
                "Cache-Control": "no-store",
            },
        )
    except subprocess.TimeoutExpired as error:
        raise HTTPException(status_code=504, detail="Document conversion timed out.") from error
    finally:
        if workspace.exists():
            _remove_workspace(str(workspace))
