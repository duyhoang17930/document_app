import 'package:document_app/design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('selection snapshots cannot mutate each other or their source', () {
    final input = {'a'};
    final selection = UiSelection(selected: input);
    input.add('b');
    expect(selection.selected, {'a'});
    expect(() => selection.selected.add('b'), throwsUnsupportedError);
    final next = selection.toggle('b');
    expect(next.active, isTrue);
    expect(next.selected, {'a', 'b'});
    expect(selection.selected, {'a'});
    expect(next.toggle('a').selected, {'b'});
    expect(next.retain(['b']).selected, {'b'});
    expect(next.clear().active, isFalse);
    expect(next.clear().selected, isEmpty);
  });

  test('draft filters do not publish until the caller applies them', () {
    final applied = UiFilter<String>(types: {'docx'}, query: 'budget');
    final draft = applied.copyWith(types: {'xlsx'}, sort: UiSortOrder.name);
    expect(applied.types, {'docx'});
    expect(applied.sort, UiSortOrder.newest);
    expect(draft.types, {'xlsx'});
    expect(draft.query, 'budget');
    expect(() => draft.types.clear(), throwsUnsupportedError);
  });
}
