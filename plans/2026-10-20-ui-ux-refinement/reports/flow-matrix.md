# Usage-flow evidence (2026-10-20)

| Journey | Automated evidence and recovery | Native remainder |
|---|---|---|
| Import -> app copy -> edit -> save/reopen | Native document_journeys fixture copies original DOCX, edits copy; XLSX formulas/PPTX shapes/PDF annotations reopen. Core atomic write and file rename checks cover failures/source protection. | System picker permission/cancel and provider behavior |
| Create -> type/template -> name -> editor -> Recent | document_flows_test cancels before any write, rejects empty name, creates named XLSX and checks library registration/destination; template_navigation_test covers category/search/back. | Native keyboard and visual comparison |
| Files -> search/filter -> action | Responsive routes and file action tests; existing Files load version guards stale requests; tool test filters out selected input and still opens that exact document. | External export/share sheet return |
| Tools -> compatible input/options -> output | tool_contract_test; word_pdf_tool_ui_test validates produced bytes and cancellation/no publication; report_ui_regressions verifies multi-output save; document_flows_test retains filtered input. | System print/share; camera provider |
| Dirty exit -> Save/Discard/Cancel | Word save/persistence tests cover canceled exit and failed save; non-Word dispatcher serializes pending commands and guards exit. | Native back gesture/keyboard |
| Interrupted session -> restore/discard | library_recovery_test, Word autosave/recovery and atomic writer suites preserve committed source and draft artifacts. | Process-kill timing on device |
| Scan -> crop/review/OCR -> output | Existing engine_scan, crop and output checks use synthetic data. Scanner platform exceptions retain error feedback. | Physical camera permission, cancel and image quality |

Changes: template creation now asks for a validated name before writing; Tools keeps compatible inputs separate from filtered display, auto-selects imports, disables selection changes while busy, rejects stale loads, and offers retry on load failure. Native integration test is a storage/engine journey, not proof of system picker, WebView or camera UX.

No personal files, source overwrites, or cloud uploads are used. Platform-dependent steps remain explicitly pending rather than inferred from widget checks.
