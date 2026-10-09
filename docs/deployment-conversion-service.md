# Deploying the conversion service

1. Build and run `services/conversion` with Docker Compose on a private host.
2. Put an HTTPS reverse proxy in front of port 8080; do not expose the Compose
   port directly to the public internet.
3. Keep request size, timeout, memory, CPU, and rate limits enabled. Monitor
   status codes and latency, not uploaded filenames or document payloads.
4. Verify `/healthz` and `/v1/capabilities` from the app environment.
5. Run conversion smoke tests with representative DOCX, XLSX, and PPTX files,
   then verify temporary workspaces are removed and no content appears in
   service logs.

The service is optional. If it is unavailable, the app must keep local file
editing, scanning, PDF viewing, and export usable and should report a clear
retryable error for the requested network conversion.
