# DocumentApp conversion service

This is an optional, self-hosted Office-to-PDF service for the Flutter app.
Offline editing, scanning, and PDF tools do not depend on it. The mobile app
must obtain explicit `networkConversion` consent before uploading a document.

The service intentionally exposes a small API:

- `GET /healthz` — liveness check.
- `GET /v1/capabilities` — advertised formats and limits.
- `POST /v1/convert` — multipart fields `file` and `target=pdf`.

The container runs LibreOffice as an unprivileged user, limits request size and
conversion time, uses an isolated temporary workspace, and deletes workspace
data after each request. Logs contain request metadata only; document names,
contents, and extracted text must not be logged.

Run locally with Docker Compose:

```sh
docker compose up --build
```

Expose the service through an HTTPS reverse proxy before using it outside a
trusted development machine. The app accepts plain HTTP only for localhost
development endpoints.
