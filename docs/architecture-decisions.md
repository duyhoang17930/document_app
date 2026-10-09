# Architecture Decisions

## ADR-001 — Keep the root Flutter project as the app

**Status:** accepted for Phase 01.

The repository already contains Android/iOS platform folders at its root. Keep
them there and add modular Dart packages below `packages/`. Moving platform
folders into a new `app/` package adds migration risk without product value.

## ADR-002 — Gate document engines with feasibility spikes

**Status:** accepted for Phase 01.

PDF annotation persistence, password operations, scanner parity, and OOXML
round-trip are high-risk. The implementation must prove each behavior with
fixtures before exposing it as supported UI. Unsupported behavior gets a
capability flag and a clear message.

## ADR-003 — Patch OOXML instead of rebuilding files

**Status:** required by product requirements.

The editor surface is a projection of the source document. Save operations
patch changed XML parts and copy untouched ZIP entries. Unknown content remains
opaque to protect user files.

## Open decisions

- Final product name, application ID, and bundle ID.
- Pinned Flutter/Dart baseline and dependency versions.
- PDF mutation adapter after the Phase 01 spike.
- iOS validation device/CI and final minimum iOS version.
