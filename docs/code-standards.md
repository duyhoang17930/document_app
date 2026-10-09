# DocumentApp Code Standards

## Dart and Flutter

- Prefer immutable models, explicit types, `const` widgets, and small focused
  classes.
- Keep domain code independent from Flutter widgets where possible.
- Use Riverpod providers for lifecycle and async state; do not hide global
  mutable state in widgets.
- Use go_router for app routes and typed route data where practical.
- Keep platform channels behind interfaces and test fake implementations.
- Return typed failures for expected user errors; do not use exceptions as the
  normal control flow for canceled actions.

## Naming and organization

- Dart files: `snake_case.dart`.
- Markdown files: descriptive kebab-case.
- Classes: `PascalCase`; methods/fields: `camelCase`; constants:
  `camelCase` unless a project-wide token convention requires otherwise.
- Group by feature/engine responsibility, not by widget type alone.
- Keep files under 200 lines where practical; split large widgets/services.

## Testing

- Test behavior and contracts, not private implementation details.
- Every file-engine mutation needs a fixture and reopen test.
- Every bug gets a regression test.
- Prefer deterministic fake clocks, file systems, and services.
- Do not put real personal documents or credentials in fixtures.
