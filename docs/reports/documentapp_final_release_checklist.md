# DocumentApp final release checklist

**Current decision: NOT READY.** The final Flutter suite is green (712 passed, 24 skipped, 0 failed), but this checklist tracks the remaining work before submitting a release to Google Play or the App Store. A passing build alone does not clear the listed compatibility or licensing gates.

## Release blockers

- [ ] Resolve the Syncfusion PDF license for the actual publisher and distribution model. Record the applicable commercial license or the approved Community License and evidence that every eligibility condition is met. The current dependency is `syncfusion_flutter_pdf` 33.2.13.
- [ ] Resolve SuperDoc 1.47.2 licensing for the shipped editor. Record legal approval for AGPLv3 compliance or the commercial license that covers this app and its distribution.
- [ ] Reconcile the stale dependency/license matrix with the current lockfile, Flutter/Dart versions, package licenses, bundled assets, and required notices. Have the final notice bundle reviewed before submission.
- [x] Triage and close the 59 failures from the initial full-suite run. The final suite passes; stale selectors, test setup/waits, goldens, and confirmed layout defects were corrected against current behavior.
- [x] Resolve the four Word chrome golden mismatches and the compact editor workflow's stale widget finder. The updated goldens and workflow tests pass.
- [x] Fix the phone vertical-merge row sizing assertion and verify the regression test at supported small-screen sizes.
- [ ] Verify the editor's native keyboard behavior on Android and iOS. The host widget tests pass against the current `hideAnimated` behavior; device checks remain open.

## Platform and device verification

- [ ] Build and run the release candidate on a supported physical Android phone. Exercise launch/resume, local files, camera capture and permissions, scan crop/rotate, OCR, PDF viewer, print, share, storage access, and cancellation.
- [ ] Build and run on a physical iPhone and iPad, including camera permission, file import/export, OCR fallback, printing, sharing, keyboard behavior, rotation, and app restart.
- [ ] Re-run the core tool workflows on at least one low-memory Android device. Record repeated measurements (median and p95) for startup, large conversions, OCR, PDF rendering, and sampled/peak memory.
- [ ] Verify native Android and iOS share sheets deliver the expected file bytes, MIME type, filename, and readable temporary-file access to at least one receiving app.
- [ ] Verify native print dialogs from Tools, the file viewer, and conversion results; confirm each dialog receives the current output rather than a stale file.
- [ ] Exercise app restart and recent-document persistence for converted, annotated, signed, merged, split, locked/unlocked, and scanned outputs.

## Output and workflow verification

- [ ] Complete and retain evidence for all 14 cross-tool chains in the final QA report, including reopen checks after Save/Save As.
- [ ] Compare XLSX and PPTX PDFs with a valid independent Office renderer. Specifically inspect print areas, pagination, page setup, charts, fonts, shapes, and long text; current semantic coverage does not prove visual parity.
- [ ] Validate ZIP extraction with nested paths, Unicode filenames, duplicate names, empty selection, corrupt source, and source immutability. Keep the UI description clear that this tool creates ZIP archives rather than compressing PDF contents.
- [ ] Verify PDF encryption strength, wrong-password behavior, source preservation, and output reopen on the supported Android and iOS release builds.
- [ ] Verify signature placement, scaling, rotation, save/reopen, and product wording. Keep the feature described as an image signature; it is not a PKI digital signature.
- [ ] Run the full suite, focused engine/tool suites, Android integration suite, analyzer, formatter gate, and `git diff --check` on the exact release candidate. Triage every failure as product defect, stale test, environment limitation, or intentionally skipped coverage.

## Submission preparation

- [ ] Update store privacy disclosures to match the offline-first behavior and the explicitly user-initiated Google Drive/Dropbox connections. Confirm permissions and privacy labels against the final binaries.
- [ ] Review camera, photo/library, document storage, and network permission declarations in Android and iOS manifests.
- [ ] Confirm bundled OCR models, fonts, SuperDoc assets, attribution notices, and package notices are present in both store builds.
- [ ] Produce signed release builds, install them cleanly, and run a final smoke check from fresh install through export, reopen, share, print, and restart.
- [ ] Attach the final QA report, test logs, device/build details, license evidence, and approved store metadata to the release record.

## Current verification limits

- Android evidence is from an Android 17 x86_64 emulator in Profile mode. No physical Android device was available.
- iOS build/runtime and real-device behavior were not tested in this Windows environment.
- Microsoft Office visual comparison was unavailable; WPS automation was not a trustworthy reference and LibreOffice was absent.
- The final full-suite run passed 712 tests, skipped 24, and had 0 failures. The previous JSON run's 939 `testDone` events included 203 hidden runner/lifecycle results; it contained 59 failing cases among 736 actual cases. See [the final QA report](documentapp_final_17_tools_qa_report.md).
