# Phase 11 — Conversion Backend, Cloud, OCR, Settings, and P2 Features

## Context links

- `D:/Flutter/document_app/requirement/files/01-tong-quan.md`
- `D:/Flutter/document_app/requirement/files/02-tinh-nang.md` (TOOL-05/06, FILE-02/03/08, SCAN-04, SET, ADD)
- `D:/Flutter/document_app/requirement/files/03-cong-nghe.md` (conversion and free infrastructure)
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-04-home-files-tools-templates.md`

## Overview

- Priority: P1/P2; start only after P0 flows are stable.
- Calendar: weeks 16–22.
- Goal: add network-dependent features without weakening offline behavior or privacy.

## Requirements

- Office→PDF P1 and PDF→Word P2 with explicit consent and accuracy warning.
- Remote template manifest/cache P1.
- Google Drive/Dropbox P2 with minimal scopes and OAuth2/PKCE.
- OCR P2, including Vietnamese accuracy evaluation.
- Settings SET-01–06; no VIP banner, payment, ad, or restore-purchase flow.
- Optional onboarding, version history, biometric app lock, shortcuts/widgets, tablet improvements, PDF compression, opt-in anonymous metrics.

## Architecture

Create `services/conversion/` as a separate stateless service around LibreOffice/Gotenberg or an equivalent self-hosted converter. Expose a small HTTPS API: health, capability, upload/convert, status/download if asynchronous. Use opaque job IDs, strict size/time/rate limits, temporary storage, deletion ≤30 minutes, no document-content logs, and no user account requirement.

The Flutter app uses `ConversionService` and `ConsentStore`. It never sends a file until consent is obtained for a network conversion. Cloud connectors implement `CloudFileProvider` and return app-owned copies unless edit-in-place is explicitly supported and tested.

## Related code/files

### Create

- `D:/Flutter/document_app/services/conversion/README.md`
- `D:/Flutter/document_app/services/conversion/Dockerfile`
- `D:/Flutter/document_app/services/conversion/docker-compose.yml`
- `D:/Flutter/document_app/services/conversion/src/`
- `D:/Flutter/document_app/services/conversion/tests/`
- `D:/Flutter/document_app/packages/core/lib/src/services/conversion_service.dart`
- `D:/Flutter/document_app/packages/core/lib/src/services/cloud_file_provider.dart`
- `D:/Flutter/document_app/packages/feature_settings/lib/`
- `D:/Flutter/document_app/packages/engine_scan/lib/src/ocr/`
- `D:/Flutter/document_app/docs/privacy-data-flow.md`
- `D:/Flutter/document_app/docs/deployment-conversion-service.md`

### Modify

- `D:/Flutter/document_app/packages/feature_tools/lib/`
- `D:/Flutter/document_app/packages/feature_templates/lib/`
- `D:/Flutter/document_app/packages/core/lib/src/database/`
- `D:/Flutter/document_app/lib/l10n/app_en.arb`
- `D:/Flutter/document_app/lib/l10n/app_vi.arb`

## Implementation steps

1. Define and version the conversion API contract before choosing a hosting provider.
2. Containerize conversion with non-root execution, temporary workspace, timeouts, resource limits, health check, and cleanup.
3. Add contract tests and a local Docker test path; never make backend availability a prerequisite for offline tools.
4. Add Office→PDF adapters and result provenance; add PDF→Word as an explicitly approximate P2 feature.
5. Add template manifest hosting and checksum/cache invalidation.
6. Implement Drive/Dropbox connectors only after OAuth redirect, scope, privacy, and token-storage decisions are approved.
7. Evaluate OCR on a Vietnamese accented fixture set; enable only if accuracy is acceptable.
8. Implement settings, help, licenses, privacy/terms links, theme, locale, thumbnails, and support links.
9. Add P2 items one at a time behind capability flags and with an owner/exit criterion.

## Todo

- [ ] Conversion API contract and deletion test pass.
- [ ] Consent prompt, offline fallback, progress, cancel, retry, and error messages pass.
- [ ] Template remote cache has checksum/version validation.
- [ ] OAuth tokens use secure storage and minimal scopes.
- [ ] Settings exclude commerce features.
- [ ] Each ADD item is accepted, deferred, or removed explicitly.

## Success criteria

- A user can convert Office files with clear consent and no source overwrite.
- A backend outage leaves all offline features usable.
- Server logs contain metadata only, not document content.
- P2 features never destabilize P0 flows.

## Risks and mitigation

- Free hosting may not support LibreOffice memory requirements. Maintain local Docker/VPS deployment and rate limits; do not promise a free public service until load tested.
- OAuth verification can delay release. Ship local files first and keep cloud connectors optional.
- OCR Vietnamese accuracy may be insufficient. Keep OCR P2 and show confidence/limitations.

## Security considerations

- HTTPS/TLS, strict MIME/size validation, isolated temp directories, no macros, deletion verification, rate limiting, and abuse controls.
- OAuth scopes: Drive `drive.file`; Dropbox app folder only where sufficient.
- Do not collect analytics by default; if enabled, make it opt-in and document every event.

## Next steps

Phase 12 validates the complete app, backend, privacy story, and release package.
