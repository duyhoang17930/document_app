import 'dart:io';

import 'package:flutter/material.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';

import 'spreadsheet_document.dart';

final class XlsxEngine implements DocumentEngine<SpreadsheetDocument> {
  const XlsxEngine();

  @override
  DocumentFileType get fileType => DocumentFileType.xlsx;

  @override
  Future<SpreadsheetDocument> open(Uri source, {String? password}) async {
    if (source.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file XLSX source');
    }
    return SpreadsheetDocument(
      OoxmlPackage.open(await File(source.toFilePath()).readAsBytes()),
    );
  }

  @override
  Widget buildViewer(SpreadsheetDocument model) =>
      SpreadsheetGrid(document: model);

  @override
  void perform(EditCommand command, SpreadsheetDocument model) =>
      command.apply();

  @override
  Future<void> save(SpreadsheetDocument model, Uri target) async {
    if (target.scheme != 'file') {
      throw const UnsupportedFileFailure('non-file XLSX target');
    }
    await File(
      target.toFilePath(),
    ).writeAsBytes(model.package.encode(), flush: true);
  }

  @override
  Future<Uri> export(SpreadsheetDocument model, String format) {
    throw UnsupportedFileFailure(format);
  }
}

class SpreadsheetGrid extends StatefulWidget {
  const SpreadsheetGrid({required this.document, super.key});

  final SpreadsheetDocument document;

  @override
  State<SpreadsheetGrid> createState() => _SpreadsheetGridState();
}

class _SpreadsheetGridState extends State<SpreadsheetGrid> {
  late final Map<String, TextEditingController> _controllers;
  String _activeAddress = 'A1';

  static const _columns = ['A', 'B', 'C', 'D', 'E', 'F'];
  static const _rows = 20;

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final address in [
        for (var row = 1; row <= _rows; row++)
          for (final column in _columns) '$column$row',
      ])
        address: TextEditingController(
          text: widget.document.readCell(address).value ?? '',
        ),
    };
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            controller: _controllers[_activeAddress],
            onChanged: (value) => _setValue(_activeAddress, value),
            decoration: const InputDecoration(
              prefixIcon: Padding(
                padding: EdgeInsets.all(12),
                child: Text('fx'),
              ),
              hintText: 'Formula or value',
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Table(
                defaultColumnWidth: const FixedColumnWidth(112),
                border: TableBorder.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                children: [
                  TableRow(
                    children: [
                      _headerCell(''),
                      for (final column in _columns) _headerCell(column),
                    ],
                  ),
                  for (var row = 1; row <= _rows; row++)
                    TableRow(
                      children: [
                        _headerCell('$row'),
                        for (final column in _columns) _cell('$column$row'),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        Row(
          children: [
            IconButton(
              onPressed: _addSheet,
              icon: const Icon(Icons.add),
              tooltip: 'Add sheet',
            ),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final part in widget.document.sheetParts)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(_sheetLabel(part)),
                          selected: widget.document.sheetPart == part,
                          onSelected: (_) => _selectSheet(part),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: () => _setValue(_activeAddress, '=SUM(A1:B1)'),
              child: const Text('SUM'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _headerCell(String text) {
    return Container(
      height: 30,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Text(text),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _addSheet() {
    final part = widget.document.addSheet();
    _syncControllers();
    setState(() {});
    _showMessage('${_sheetLabel(part)} added.');
  }

  void _selectSheet(String part) {
    widget.document.selectSheet(part);
    _syncControllers();
    setState(() {});
  }

  void _syncControllers() {
    for (final entry in _controllers.entries) {
      final value = widget.document.readCell(entry.key).value ?? '';
      if (entry.value.text == value) continue;
      entry.value.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
  }

  String _sheetLabel(String part) {
    final match = RegExp(r'sheet(\d+)\.xml$').firstMatch(part);
    return 'Sheet ${match?.group(1) ?? '?'}';
  }

  Widget _cell(String address) {
    return GestureDetector(
      onTap: () => setState(() => _activeAddress = address),
      child: Container(
        height: 38,
        color: _activeAddress == address
            ? Theme.of(context).colorScheme.primaryContainer
            : Theme.of(context).colorScheme.surface,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: TextField(
          controller: _controllers[address],
          onTap: () => setState(() => _activeAddress = address),
          onChanged: (value) => _setValue(address, value),
          decoration: const InputDecoration(
            border: InputBorder.none,
            isDense: true,
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ),
    );
  }

  void _setValue(String address, String value) {
    if (value.startsWith('=')) {
      widget.document.setFormula(address, value);
    } else {
      widget.document.setText(address, value);
    }
  }
}
