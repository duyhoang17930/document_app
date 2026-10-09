# Privacy and data flow

DocumentApp is offline-only. Imported files, drafts, editor state, scans, and
exports stay on the device unless the user uses an operating-system share or
file-export surface.

| Operation | Network by default | User consent | Data retained |
| --- | --- | --- | --- |
| Local open/edit/save | No | No | App-owned copy and draft journal |
| Office to PDF | No | Not available | No server copy; local export only |
| Templates | No | No | Bundled/local app files only |
| Cloud import/export | No | Not available | No cloud token or cloud file copy |
| OCR | No | Not available | No remote OCR data flow |

No backend, upload endpoint, OAuth connector, remote template host, or remote
OCR service is part of this build. This keeps the privacy boundary small and
means core workflows remain usable without an account or network connection.

There are no ads, tracking, payment, subscription, restore-purchase, VIP, or
paywall flows in the product. Anonymous diagnostics, if added later, must be
opt-in and must not contain document content or names.
