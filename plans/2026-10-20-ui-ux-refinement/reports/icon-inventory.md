# Icon and layout audit

User scope: icons inside Word, Excel, PDF and PowerPoint, not the launcher.
Android and iOS launcher assets are unchanged. No new raster assets or icon dependencies.

- Editor headers, ribbons and menus use bundled Material rounded glyphs; semantic labels and existing typed command IDs remain stable.
- Common header actions use 24dp glyphs in 48dp targets. Selected actions use shared semantic surfaces.
- Document badges use 24dp defaults and 12dp corners. Tool badges share the same treatment.
- Main route cards and grids adapt to text scale; filters wrap. Card ink clipping follows the outer surface, with padding inside.
- Larger text intentionally increases chrome height and permits horizontal ribbon scrolling instead of shrinking tap targets.

Tests: responsive_routes_test, design_system, shell_golden_test, and affected Word UI regressions. Native visual comparison remains pending.
