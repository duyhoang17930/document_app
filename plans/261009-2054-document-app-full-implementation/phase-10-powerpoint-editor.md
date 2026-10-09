# Phase 10 — PowerPoint/PPTX Editor

## Context links

- `D:/Flutter/document_app/requirement/files/02-tinh-nang.md` (PPT)
- `D:/Flutter/document_app/requirement/files/03-cong-nghe.md` (PPTX Engine)
- `D:/Flutter/document_app/requirement/files/04-giao-dien.md` (PPT toolbar)
- `D:/Flutter/document_app/plans/261009-2054-document-app-full-implementation/phase-07-ooxml-infrastructure.md`

## Overview

- Priority: PPT-01/02/03 P0; PPT-04/05 P1; PPT-06 P2.
- Calendar: weeks 14–20.
- Goal: render and edit supported slide objects while preserving unsupported slide XML.

## Requirements

- Render slides, text boxes, shapes, images, backgrounds, theme/layout basics.
- Select/move/resize/rotate objects and edit text.
- Insert images/camera/shapes; implement the 14 required shapes.
- Layer ordering and basic formatting.
- Slide thumbnails/add/delete/duplicate/reorder P1.
- Presentation mode/casting P2.

## Architecture

`engine_pptx` maps EMU coordinates to logical slide points, renders with CustomPainter/TextPainter/Image, and writes object-level patch commands. Unsupported animations, transitions, SmartArt, and embedded charts remain opaque and show a limitation banner.

## Related code/files

### Create

- `D:/Flutter/document_app/packages/engine_pptx/lib/engine_pptx.dart`
- `D:/Flutter/document_app/packages/engine_pptx/lib/src/model/`
- `D:/Flutter/document_app/packages/engine_pptx/lib/src/rendering/`
- `D:/Flutter/document_app/packages/engine_pptx/lib/src/interaction/`
- `D:/Flutter/document_app/packages/engine_pptx/lib/src/patches/`
- `D:/Flutter/document_app/packages/engine_pptx/test/`

### Modify

- `D:/Flutter/document_app/packages/feature_home/lib/`
- `D:/Flutter/document_app/packages/design_system/lib/src/widgets/editor_toolbar/`
- `D:/Flutter/document_app/packages/core/lib/src/editing/`

## Implementation steps

1. Parse slide relationships, layouts, masters, theme colors/fonts, shapes, text, and image references.
2. Build slide viewport with zoom and selection overlay.
3. Implement object hit testing, drag/resize/rotate handles, snap rules, and keyboard deletion.
4. Implement text editing and formatting commands.
5. Implement image insertion and the 14 required shape constructors.
6. Implement layer ordering and background/border formatting.
7. Implement slide thumbnails and slide operations.
8. Add static presentation mode; defer casting until platform requirements are accepted.
9. Add save/reopen fixtures for each object type.

## Todo

- [ ] PPT-01/02/03 pass fixture and widget tests.
- [ ] Shape palette is original and localized.
- [ ] Unsupported animations/SmartArt remain intact.
- [ ] PPT-05 is complete before claiming a usable multi-slide editor.
- [ ] PPT-06 is explicitly marked P2 or released after device testing.

## Success criteria

- A supported object can be edited and reopened without corrupting the PPTX.
- Slide coordinate transforms remain correct at zoom levels and orientations.
- A multi-slide deck can be navigated and reordered.

## Risks and mitigation

- PowerPoint layout fidelity is difficult. Prefer static rendering with warnings over silently incorrect placement.
- Theme inheritance is complex. Preserve source XML and implement a bounded subset with fixtures.

## Security considerations

- Do not execute embedded OLE, macros, links, or media scripts.
- Validate image size/type before decoding.

## Next steps

Phase 11 optional network features are deferred by product decision; Phase 12
performs full cross-engine regression and release hardening.
