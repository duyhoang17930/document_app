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

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final address in const ['A1', 'B1', 'A2', 'B2'])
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
    final cells = [
      for (final address in const ['A1', 'B1', 'A2', 'B2'])
        widget.document.readCell(address),
    ];
    return Table(
      border: TableBorder.all(
        color: Theme.of(context).colorScheme.outlineVariant,
      ),
      children: [
        for (final cell in cells)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(cell.address),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: TextField(
                  controller: _controllers[cell.address],
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                  onChanged: (value) =>
                      widget.document.setText(cell.address, value),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
