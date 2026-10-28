import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PDF icon foreground replaces pale gray and keeps color accents', () {
    const mapper = EditorIconForegroundMapper(Colors.black);
    expect(
      mapper.substitute(null, 'path', 'stroke', const Color(0xffb9bcbe)),
      Colors.black,
    );
    expect(
      mapper.substitute(null, 'path', 'stroke', const Color(0xffb6b8b9)),
      Colors.black,
    );
    expect(
      mapper.substitute(null, 'path', 'stroke', const Color(0xfff4df18)),
      const Color(0xfff4df18),
    );
    const dark = EditorIconForegroundMapper(Colors.white);
    expect(
      dark.substitute(null, 'path', 'stroke', const Color(0xff333333)),
      Colors.white,
    );
  });
  testWidgets('compact editor action keeps a long label within ribbon height', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(58, 46);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const label = 'Insert from document camera';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 58,
            height: 46,
            child: EditorActionButton(
              compact: true,
              action: EditorActionView(
                id: 'camera',
                label: label,
                icon: Icons.camera_alt_outlined,
                onPressed: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    final labelText = tester.widget<Text>(find.text(label));
    expect(labelText.maxLines, 1);
    expect(labelText.overflow, TextOverflow.ellipsis);
    expect(
      tester
          .widgetList<Semantics>(find.byType(Semantics))
          .any((semantics) => semantics.properties.label == label),
      isTrue,
    );
  });
}
