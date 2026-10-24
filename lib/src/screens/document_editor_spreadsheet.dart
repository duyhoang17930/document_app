part of 'non_word_document_editor_page.dart';

extension _EditorSpreadsheetActions on _NonWordDocumentEditorPageState {
  Future<void> _handleSpreadsheetAction(
    SpreadsheetDocument spreadsheet,
    String action,
  ) async {
    final range = _selectedSpreadsheetCell;
    final address = _spreadsheetActiveAddress(range);
    final column = RegExp(r'^[A-Z]+').firstMatch(address)?.group(0) ?? 'A';
    final row =
        int.tryParse(RegExp(r'[0-9]+$').firstMatch(address)?.group(0) ?? '1') ??
        1;
    if (_mode == 'Formula' && _spreadsheetFormulaGroups.containsKey(action)) {
      await _showFormulaGroup(spreadsheet, address, action);
      return;
    }
    if ((_mode == 'Format' && {'Width', 'Height'}.contains(action)) ||
        (_mode == 'Edit' &&
            {'Font size', 'Text color', 'Fill color'}.contains(action))) {
      final typed = EditorAction.values.firstWhere(
        (value) => value.command == action,
      );
      final l = AppLocalizations.of(context);
      final style = spreadsheet.styleFor(address);
      if (action.endsWith('color')) {
        final hex = action == 'Text color' ? style.fontColor : style.fillColor;
        final color = await showDocumentColorPicker(
          context,
          current: _editorColor(hex),
          title: action == 'Fill color' ? l.editorFillColor : l.editorTextColor,
        );
        if (color == null || !mounted) return;
        _applySpreadsheetMutation(
          () => spreadsheet.setCellStyleRange(
            range,
            action == 'Text color'
                ? SpreadsheetCellStyle(fontColor: editorColorHex(color))
                : SpreadsheetCellStyle(fillColor: editorColorHex(color)),
          ),
        );
      } else {
        final initial = action == 'Width'
            ? spreadsheet.columnWidthUnits(column)
            : action == 'Height'
            ? spreadsheet.rowHeight(row)
            : style.fontSize ?? 11;
        final maximum = action == 'Width' ? 255.0 : 409.0;
        final number = await showEditorNumberDialog(
          context,
          title: typed.label(l),
          initialValue: initial,
          min: 1,
          max: maximum,
          errorLabel: l.editorNumberRange('1', maximum.toInt().toString()),
          cancelLabel: l.cancel,
          applyLabel: l.editorApply,
        );
        if (number == null || !mounted) return;
        _applySpreadsheetMutation(() {
          if (action == 'Width') {
            spreadsheet.setColumnWidth(column, number);
          } else if (action == 'Height') {
            spreadsheet.setRowHeight(row, number);
          } else {
            spreadsheet.setCellStyleRange(
              range,
              SpreadsheetCellStyle(fontSize: number),
            );
          }
        });
      }
      return;
    }
    if (_mode == 'Formula' &&
        _spreadsheetFormulaGroups.values.any(
          (functions) => functions.contains(action),
        )) {
      final formula = await promptSpreadsheetFormula(context, action);
      if (formula != null && mounted) {
        _applySpreadsheetMutation(
          () => spreadsheet.setFormula(address, formula),
        );
      }
      return;
    }
    if (_mode == 'Edit') {
      switch (action) {
        case 'Find/Replace':
          await _showSpreadsheetFindReplace(spreadsheet);
          return;
        case 'Fill down':
          _applySpreadsheetMutation(() => spreadsheet.fillDown(range));
          return;
        case 'Fill right':
          _applySpreadsheetMutation(() => spreadsheet.fillRight(range));
          return;
        case 'Sort ascending':
          _applySpreadsheetMutation(() => spreadsheet.sortRange(range));
          return;
        case 'Sort descending':
          _applySpreadsheetMutation(
            () => spreadsheet.sortRange(range, ascending: false),
          );
          return;
        case 'Filter':
          _applySpreadsheetMutation(() => spreadsheet.setAutoFilter(range));
          return;
        case 'Copy':
          await Clipboard.setData(
            ClipboardData(text: spreadsheet.copyRangeAsTsv(range)),
          );
          _transientActionApplied = true;
          return;
        case 'Cut':
          await Clipboard.setData(
            ClipboardData(text: spreadsheet.copyRangeAsTsv(range)),
          );
          _applySpreadsheetMutation(() => spreadsheet.clearRange(range));
          return;
        case 'Paste':
          final data = await Clipboard.getData(Clipboard.kTextPlain);
          if (data?.text != null) {
            _applySpreadsheetMutation(
              () => spreadsheet.pasteTsv(address, data!.text!),
            );
          }
          return;
        case 'Bold':
          _applySpreadsheetMutation(
            () => spreadsheet.toggleRangeStyle(range, 'Bold'),
          );
          return;
        case 'Italic':
          _applySpreadsheetMutation(
            () => spreadsheet.toggleRangeStyle(range, 'Italic'),
          );
          return;
        case 'Underline':
          _applySpreadsheetMutation(
            () => spreadsheet.toggleRangeStyle(range, 'Underline'),
          );
          return;
        case 'Strike':
          _applySpreadsheetMutation(
            () => spreadsheet.toggleRangeStyle(range, 'Strike'),
          );
          return;
        case 'Align left':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(horizontalAlignment: 'left'),
            ),
          );
          return;
        case 'Align center':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(horizontalAlignment: 'center'),
            ),
          );
          return;
        case 'Align right':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(horizontalAlignment: 'right'),
            ),
          );
          return;
        case 'Align middle':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(verticalAlignment: 'center'),
            ),
          );
          return;
      }
      return;
    }
    if (_mode == 'Format') {
      FocusScope.of(context).unfocus();
      _applySpreadsheetMutation(() {
        switch (action) {
          case 'Merge':
            spreadsheet.mergeCells(range);
            break;
          case 'Unmerge':
            spreadsheet.unmergeCells(range);
            break;
          case 'Number':
            spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(numberFormat: 'number'),
            );
            break;
          case 'Currency':
            spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(numberFormat: 'currency'),
            );
            break;
          case 'Percent':
            spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(numberFormat: 'percent'),
            );
            break;
          case 'Wrap':
            spreadsheet.toggleRangeStyle(range, 'Wrap');
            break;
          case 'Border':
            spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(
                borderStyle: 'thin',
                borderColor: '#94A3B8',
              ),
            );
            break;
        }
      });
      return;
    }
    if (_mode == 'Insert') {
      switch (action) {
        case 'Insert row':
          _applySpreadsheetMutation(() => spreadsheet.insertRows(row));
          return;
        case 'Delete row':
          _applySpreadsheetMutation(() => spreadsheet.deleteRows(row));
          return;
        case 'Insert column':
          _applySpreadsheetMutation(() => spreadsheet.insertColumns(column));
          return;
        case 'Delete column':
          _applySpreadsheetMutation(() => spreadsheet.deleteColumns(column));
          return;
        case 'Freeze row':
          _applySpreadsheetMutation(
            () => spreadsheet.setFreezePanes(rows: row),
          );
          return;
        case 'Freeze column':
          _applySpreadsheetMutation(
            () => spreadsheet.setFreezePanes(
              columns: spreadsheetColumnNumber(column) + 1,
            ),
          );
          return;
      }
      return;
    }
    _showCapability('$action is not available for this spreadsheet yet.');
  }

  Future<void> _showFormulaGroup(
    SpreadsheetDocument spreadsheet,
    String address,
    String group,
  ) async {
    final function = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            Text(group, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            for (final item in _spreadsheetFormulaGroups[group]!)
              ListTile(
                leading: const AppIconifyMaterial(Icons.functions),
                title: Text(item),
                onTap: () => Navigator.pop(context, item),
              ),
          ],
        ),
      ),
    );
    if (function == null || !mounted) return;
    final formula = await promptSpreadsheetFormula(context, function);
    if (formula == null || !mounted) return;
    _applySpreadsheetMutation(() => spreadsheet.setFormula(address, formula));
  }

  Future<void> _showSpreadsheetFindReplace(
    SpreadsheetDocument spreadsheet,
  ) async {
    final find = TextEditingController();
    final replace = TextEditingController();
    final route = DialogRoute<List<String>>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context).uiFindAndReplace),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: find,
              autofocus: true,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).uiFind,
              ),
            ),
            TextField(
              controller: replace,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).uiReplaceWith,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, [find.text, replace.text]),
            child: Text(AppLocalizations.of(context).uiReplaceAll),
          ),
        ],
      ),
    );
    final values = await Navigator.of(context).push(route);
    await route.completed;
    find.dispose();
    replace.dispose();
    if (!mounted || values == null || values.isEmpty || values.first.isEmpty) {
      return;
    }
    var changed = 0;
    _applySpreadsheetMutation(
      () => changed = spreadsheet.findAndReplace(values.first, values[1]),
    );
    if (mounted) {
      _showCapability('$changed cell(s) replaced.');
    }
  }

  void _applySpreadsheetMutation(void Function() mutation) {
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet == null) return;
    _spreadsheetSession?.commit();
    final edit = spreadsheet.edit(mutation);
    if (edit != null) _history.recordApplied(edit);
    _spreadsheetSession?.refresh();
    _refreshViewer();
  }

  int spreadsheetColumnNumber(String column) {
    var result = 0;
    for (final code in column.codeUnits) {
      result = result * 26 + code - 64;
    }
    return result - 1;
  }

  String _spreadsheetActiveAddress(String selection) =>
      selection.split(':').first;
}

Color? _editorColor(String? value) {
  if (value == null) return null;
  final hex = value.replaceAll('#', '');
  final rgb = int.tryParse(hex.length == 8 ? hex.substring(2) : hex, radix: 16);
  return rgb == null ? null : Color(0xff000000 | rgb);
}

Object? _sheetStyleValue(SpreadsheetCellStyle s, EditorAction action) =>
    switch (action) {
      EditorAction.bold => s.bold,
      EditorAction.italic => s.italic,
      EditorAction.underline => s.underline,
      EditorAction.strike => s.strikeThrough,
      EditorAction.wrap => s.wrapText,
      EditorAction.border => s.borderStyle != null,
      EditorAction.alignLeft => (s.horizontalAlignment ?? 'left') == 'left',
      EditorAction.alignCenter => s.horizontalAlignment == 'center',
      EditorAction.alignRight => s.horizontalAlignment == 'right',
      EditorAction.alignMiddle => s.verticalAlignment == 'center',
      EditorAction.number => s.numberFormat == 'number',
      EditorAction.currency => s.numberFormat == 'currency',
      EditorAction.percent => s.numberFormat == 'percent',
      EditorAction.fontSize => s.fontSize ?? 11.0,
      EditorAction.textColor => s.fontColor,
      EditorAction.fillColor => s.fillColor,
      _ => null,
    };
