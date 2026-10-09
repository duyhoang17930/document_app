# Phase 11 — Optional Network Features (Deferred)

## Context links

- `D:/Flutter/document_app/requirement/files/01-tong-quan.md`
- `D:/Flutter/document_app/requirement/files/02-tinh-nang.md` (TOOL-05/06, FILE-02/03/08, SCAN-04, SET, ADD)
- `D:/Flutter/document_app/requirement/files/03-cong-nghe.md` (conversion and free infrastructure)
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-04-home-files-tools-templates.md`

## Overview

- Priority: P1/P2; start only after P0 flows are stable.
- Calendar: weeks 16–22.
- Goal: record the decision not to ship network-dependent features in this
  offline-only product build.

## Product decision

The app does not need a backend for its core workflows. Office editing,
scanning, PDF viewing/export, file organization, and settings run on-device.
The optional conversion backend, cloud connectors, remote templates, and remote
OCR were removed from the implementation. They may be reconsidered only as a
separate future product decision with new privacy and operational approval.

## Requirements

- Office→PDF P1 and PDF→Word P2 with explicit consent and accuracy warning.
- Remote template manifest/cache P1.
- Google Drive/Dropbox P2 with minimal scopes and OAuth2/PKCE.
- OCR P2, including Vietnamese accuracy evaluation.
- Settings SET-01–06; no VIP banner, payment, ad, or restore-purchase flow.
- Optional onboarding, version history, biometric app lock, shortcuts/widgets, tablet improvements, PDF compression, opt-in anonymous metrics.

## Architecture

No backend architecture is included. The Flutter app has no upload client,
OAuth flow, cloud connector, remote template source, or remote OCR adapter.

## Related code/files

### Create

- No files are created for deferred network features.
- Local settings remain in `D:/Flutter/document_app/lib/features/settings/`.

### Modify

- `D:/Flutter/document_app/lib/src/screens/app_pages.dart`
- `D:/Flutter/document_app/lib/core/src/database/`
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

- [x] Backend, cloud, OCR, and remote-template features are explicitly deferred.
- [x] Settings exclude commerce features.
- [x] Privacy documentation states the app is offline-only.

## Success criteria

- All shipped features work without an account or network connection.
- No server outage can block local editing, scanning, or PDF workflows.
- Deferred network features are visible in the plan and are not advertised in the UI.
- P2 features never destabilize P0 flows.

## Risks and mitigation

- Future requests for cloud or conversion must be treated as a new scope with
  privacy, hosting, and operational review.

## Security considerations

- Keep local files inside the app sandbox and preserve the existing atomic-save
  and path-validation guarantees.
- Do not collect analytics by default; if enabled, make it opt-in and document every event.

## Next steps

Phase 12 validates the offline app, privacy story, and release package.
