part of 'xlsx_engine.dart';

extension _SpreadsheetGridControls on _SpreadsheetGridState {
  Future<void> _promptRange() async {
    final controller = TextEditingController(text: _selectionRange);
    final route = DialogRoute<String>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => AlertDialog(
        title: const Text('Select range'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'A1:D20'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (RegExp(
                r'^[A-Za-z]+[1-9][0-9]*(?::[A-Za-z]+[1-9][0-9]*)?$',
              ).hasMatch(controller.text.trim())) {
                final value = controller.text.trim().toUpperCase();
                if (value.split(':').every((address) {
                  final p = _SpreadsheetGridState._coordinate(address);
                  return p.$1 < 16384 && p.$2 <= 1048576;
                })) {
                  Navigator.pop(context, value);
                } else {
                  AppAnnouncementBar.show(
                    context,
                    message: AppLocalizations.of(context).editorSelectRange,
                    kind: AppAnnouncementKind.error,
                  );
                }
              }
            },
            child: const Text('Select'),
          ),
        ],
      ),
    );
    final range = await Navigator.of(context).push(route);
    await route.completed;
    controller.dispose();
    if (!mounted || range == null) return;
    _updateState(() {
      _expandTo(range);
      _selectionRange = range;
      _activeAddress = range.split(':').first;
      _selectionAnchor = _activeAddress;
      _session.select(_activeAddress);
    });
    widget.onSelectionChanged?.call(range);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final point = _SpreadsheetGridState._coordinate(_activeAddress);
      if (_verticalController.hasClients) {
        _verticalController.jumpTo(
          (_rowOffsets[point.$2 - 1] - _rowOffsets[_frozenRows]).clamp(
            0,
            _maxScrollExtent(_verticalController),
          ),
        );
      }
      if (_horizontalController.hasClients) {
        _horizontalController.jumpTo(
          (_columnOffsets[point.$1] - _SpreadsheetGridState._rowHeaderWidth)
              .clamp(0, _maxScrollExtent(_horizontalController)),
        );
      }
    });
  }

  Future<void> _filterColumn(int column) async {
    final range = widget.document.autoFilterRange;
    if (range == null) return;
    final bounds = range.split(':');
    final start = _SpreadsheetGridState._coordinate(bounds.first);
    final end = _SpreadsheetGridState._coordinate(bounds.last);
    final values = <String>{
      for (var row = start.$2 + 1; row <= end.$2; row++)
        widget.document
                .readCell('${_SpreadsheetGridState._columnName(column)}$row')
                .value ??
            '',
    }.toList()..sort();
    final selected = Set<String>.of(
      widget.document.filters[column - start.$1] ?? values.toSet(),
    );
    final result = await showDialog<Set<String>>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text('Filter ${_SpreadsheetGridState._columnName(column)}'),
          content: SizedBox(
            width: 300,
            height: 320,
            child: ListView(
              children: [
                CheckboxListTile(
                  title: const Text('Select all'),
                  value: selected.length == values.length,
                  onChanged: (value) => update(() {
                    selected.clear();
                    if (value == true) selected.addAll(values);
                  }),
                ),
                for (final value in values)
                  CheckboxListTile(
                    title: Text(value.isEmpty ? '(Blank)' : value),
                    value: selected.contains(value),
                    onChanged: (checked) => update(() {
                      checked == true
                          ? selected.add(value)
                          : selected.remove(value);
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, selected),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (mounted && result != null) {
      _mutate(
        () => widget.document.setFilterValues(
          column - start.$1,
          result.length == values.length ? null : result,
        ),
      );
    }
  }

  Widget _sheetBar(BuildContext context, List<SpreadsheetSheet> sheets) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: OfficeAppColors.of(context).editorChrome,
      child: Container(
        height: 36,
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        child: Row(
          children: [
            IconButton.filledTonal(
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              onPressed: widget.readOnly
                  ? null
                  : () => _mutate(() => widget.document.addSheet()),
              icon: const AppIconifyMaterial(Icons.add_rounded),
              tooltip: AppLocalizations.of(context).uiAddSheet,
            ),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final sheet in sheets)
                      GestureDetector(
                        onLongPress: widget.readOnly
                            ? null
                            : () => _sheetMenu(sheet),
                        child: InkWell(
                          onTap: () {
                            _finishEditing();
                            _session.selectSheet(sheet.part);
                            _updateState(() {
                              _activeAddress = 'A1';
                              _selectionRange = 'A1';
                              _selectionAnchor = 'A1';
                            });
                            widget.onSelectionChanged?.call('A1');
                          },
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 68),
                            height: 36,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: widget.document.sheetPart == sheet.part
                                      ? colors.primary
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                            ),
                            child: Text(
                              sheet.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: widget.document.sheetPart == sheet.part
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                                fontWeight:
                                    widget.document.sheetPart == sheet.part
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            IconButton(
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              onPressed: widget.readOnly
                  ? null
                  : () async {
                      final address = _activeAddress;
                      _finishEditing();
                      final formula = await promptSpreadsheetFormula(
                        context,
                        'SUM',
                      );
                      if (formula != null && mounted) {
                        _setValue(address, formula);
                      }
                    },
              tooltip: 'Insert SUM formula',
              // Keep the native formula glyph here. AppIconify maps this
              // code point to a Cupertino glyph that appears as a circle.
              icon: Icon(
                Icons.functions_rounded,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sheetMenu(SpreadsheetSheet sheet) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const AppIconifyMaterial(Icons.edit_outlined),
              title: Text(AppLocalizations.of(context).uiRenameSheet),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            ListTile(
              leading: const AppIconifyMaterial(Icons.arrow_back),
              title: Text(AppLocalizations.of(context).uiMoveLeft),
              onTap: () => Navigator.pop(context, 'left'),
            ),
            ListTile(
              leading: const AppIconifyMaterial(Icons.arrow_forward),
              title: Text(AppLocalizations.of(context).uiMoveRight),
              onTap: () => Navigator.pop(context, 'right'),
            ),
            ListTile(
              leading: const AppIconifyMaterial(Icons.delete_outline),
              title: Text(AppLocalizations.of(context).uiDeleteSheet),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'rename') {
      final controller = TextEditingController(text: sheet.name);
      final route = DialogRoute<String>(
        context: context,
        animationStyle: AppMotion.dialog(context),
        builder: (context) => AlertDialog(
          title: Text(AppLocalizations.of(context).uiRenameSheet),
          content: TextField(controller: controller, autofocus: true),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(AppLocalizations.of(context).cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: Text(AppLocalizations.of(context).save),
            ),
          ],
        ),
      );
      final name = await Navigator.of(context).push(route);
      await route.completed;
      controller.dispose();
      if (name != null) {
        _mutate(() => widget.document.renameSheet(sheet.part, name));
      }
      return;
    }
    _mutate(() {
      switch (action) {
        case 'left':
          widget.document.moveSheet(sheet.part, -1);
        case 'right':
          widget.document.moveSheet(sheet.part, 1);
        case 'delete':
          widget.document.deleteSheet(sheet.part);
      }
    });
  }
}
