import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color a, Color b) {
  final values = [a.computeLuminance(), b.computeLuminance()]..sort();
  return (values.last + .05) / (values.first + .05);
}

void main() {
  test('editor text and selected labels are legible in both themes', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      final colors = theme.extension<OfficeAppColors>()!;
      expect(
        contrast(colors.editorChrome, colors.onEditorChrome),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(colors.editorSelection, colors.onEditorSelection),
        greaterThanOrEqualTo(4.5),
      );
      for (final kind in DocumentSemanticColor.values) {
        expect(
          contrast(kind.editorHeader(theme.colorScheme), kind.onEditorHeader),
          greaterThanOrEqualTo(4.5),
        );
      }
    }
  });

  test('editor surface pairs survive theme copying and interpolation', () {
    final light = AppTheme.light().extension<OfficeAppColors>()!;
    final dark = AppTheme.dark().extension<OfficeAppColors>()!;
    final copied = light.copyWith(editorChrome: Colors.red);
    expect(copied.editorChrome, Colors.red);
    expect(copied.onEditorChrome, light.onEditorChrome);
    expect(copied.editorSelection, light.editorSelection);
    expect(copied.onEditorSelection, light.onEditorSelection);
    expect(copied.editorDivider, light.editorDivider);
    final middle = light.lerp(dark, .5);
    expect(
      middle.editorChrome,
      Color.lerp(light.editorChrome, dark.editorChrome, .5),
    );
    expect(
      middle.onEditorChrome,
      Color.lerp(light.onEditorChrome, dark.onEditorChrome, .5),
    );
    expect(
      middle.editorSelection,
      Color.lerp(light.editorSelection, dark.editorSelection, .5),
    );
    expect(
      middle.onEditorSelection,
      Color.lerp(light.onEditorSelection, dark.onEditorSelection, .5),
    );
    expect(
      middle.editorDivider,
      Color.lerp(light.editorDivider, dark.editorDivider, .5),
    );
  });
}
