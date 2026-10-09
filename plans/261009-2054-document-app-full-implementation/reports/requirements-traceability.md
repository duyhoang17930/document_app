# Requirements Traceability

| Plan phase | Requirement groups | Main outcome |
|---|---|---|
| 01 | Global rules, G1–G4, NFR-G4, NFR-C1, package constraints | Baseline, ADRs, compatibility/license gate, feasibility evidence |
| 02 | EDT-04/05, FILE-01/05/06, NFR-R1, NFR-S1/S4/S7, NFR-M2 | Core models, database, file locations, autosave, undo/redo, safe storage |
| 03 | HOME-01/04/05/06/07/08, EDT-01/03/06, NFR-L1/L2, NFR-A1/A2/A3 | Design system, navigation shell, localization, responsive/accessibility primitives |
| 04 | HOME-02/03/09/10, FILE-04/07, TOOL-01/02/03/04/10/11/12/13/14, TPL-01/02/04/05/06/07 | Home, file hub, tool hub, result screen, templates |
| 05 | PDF-01–08, TOOL-08/09, EDT-07/08, UF-2/UF-4 | PDF viewer, annotations, signatures, page operations, password operations |
| 06 | TOOL-07/10/12/13, SCAN-01/02/03/05, UF-5 | Scanner, image/PDF utilities, print/share, offline flows |
| 07 | WORD-01, XLS-01/02/03, PPT-01, NFR-R3/NFR-S7 | Shared OOXML ZIP/XML model, patching, round-trip safety |
| 08 | WORD-02/03/06/07/08, WORD-04/05/09, UF-1 | Word editing surface and DOCX mapping; review features late |
| 09 | XLS-04/05/06/07/08/09 | Formula engine, virtual grid, formatting, sheet operations |
| 10 | PPT-02/03/04/05/06 | PowerPoint rendering/editing, shapes, slide management, presentation |
| 11 | TOOL-05/06, TPL-05, FILE-02/03/08, SCAN-04, SET-01–06, ADD-01–07, NFR-S2/S3/S5/S6 | Conversion service, cloud integrations, OCR, settings, optional additions |
| 12 | UF-1–UF-6, NFR-P1–P9, NFR-R1–R5, NFR-C1–C4, NFR-L3/L4, NFR-M1/M3/M4, handover list | Full validation, hardening, release, and handover |

## Priority rule

P0 is implemented and validated before P1. P2 work starts only after P0/P1 gates pass. A feature may exist behind an internal capability flag while its engine is still experimental, but the UI must not claim unsupported behavior.
