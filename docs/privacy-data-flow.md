# Privacy and data flow

DocumentApp is offline-first. Imported files, drafts, and editor state stay in
the app sandbox unless the user starts an operation that explicitly requires a
network service.

| Operation | Network by default | User consent | Data retained |
| --- | --- | --- | --- |
| Local open/edit/save | No | No | App-owned copy and draft journal |
| Office to PDF | No | Yes, per network conversion policy | Conversion workspace only; deleted after request |
| Remote templates | No | Yes before download | Cached manifest/template after checksum validation |
| Cloud import/export | No | Yes, provider sign-in and operation | Provider token in secure storage; app-owned file copy |
| OCR | No | Yes if remote OCR is selected | Provider-specific; must be documented before enablement |

The conversion service must run behind HTTPS outside localhost, enforce upload
limits and timeouts, avoid content logging, and delete temporary workspaces at
the end of every request. Cloud integrations must use the narrowest available
scopes (`drive.file` for Google Drive and an app-folder scope for Dropbox).

There are no ads, tracking, payment, subscription, restore-purchase, VIP, or
paywall flows in the product. Anonymous diagnostics, if added later, must be
opt-in and must not contain document content or names.
