from __future__ import annotations

import re
from pathlib import Path

_SAFE_NAME = re.compile(r"[^A-Za-z0-9._-]")


def safe_name(value: str) -> str:
    name = _SAFE_NAME.sub("_", Path(value).name)
    return name or "document"


def conversion_command(source: Path, output: Path) -> list[str]:
    return [
        "soffice",
        "--headless",
        "--norestore",
        "--nofirststartwizard",
        "--nodefault",
        "--nolockcheck",
        "--convert-to",
        "pdf",
        "--outdir",
        str(output),
        str(source),
    ]
