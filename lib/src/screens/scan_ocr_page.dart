import '../l10n/app_localizations.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/scan/engine_scan.dart';

import '../services/tool_output_store.dart';

final class OcrReviewArgs {
  const OcrReviewArgs({required this.pages, required this.baseName});

  final List<OcrImagePage> pages;
  final String baseName;
}

class ScanOcrPage extends StatefulWidget {
  const ScanOcrPage({required this.args, super.key});

  final OcrReviewArgs args;

  @override
  State<ScanOcrPage> createState() => _ScanOcrPageState();
}

class _ScanOcrPageState extends State<ScanOcrPage> {
  final _service = const OfflineOcrService();
  final _controllers = <int, TextEditingController>{};
  List<OcrPageResult> _results = const [];
  OcrLanguage _language = OcrLanguage.englishVietnamese;
  bool _busy = false;
  bool _cancelRequested = false;
  String? _error;
  String? _progress;

  @override
  void initState() {
    super.initState();
    _runOcr();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _runOcr() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _error = null;
      _progress = AppLocalizations.of(context).actionBusy;
    });
    try {
      final results = await _service.recognizeImages(
        widget.args.pages,
        language: _language,
        isCancelled: () => _cancelRequested,
        onProgress: (completed, total) {
          if (mounted) {
            setState(
              () => _progress =
                  '${AppLocalizations.of(context).actionBusy} '
                  '($completed/$total)',
            );
          }
        },
      );
      for (final controller in _controllers.values) {
        controller.dispose();
      }
      _controllers
        ..clear()
        ..addEntries(
          results.map(
            (result) => MapEntry(
              result.pageIndex,
              TextEditingController(text: result.text),
            ),
          ),
        );
      if (mounted) setState(() => _results = results);
    } catch (_) {
      if (mounted) {
        setState(() => _error = AppLocalizations.of(context).actionFailed);
        _message(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  Future<void> _copyAll() async {
    final text = _controllers.values
        .map((controller) => controller.text.trim())
        .where((text) => text.isNotEmpty)
        .join('\n\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      _message(
        AppLocalizations.of(context).actionSucceeded,
        kind: AppAnnouncementKind.success,
      );
    }
  }

  Future<void> _export() async {
    if (_results.length != widget.args.pages.length || _busy) return;
    try {
      final pages = [
        for (var index = 0; index < _results.length; index++)
          SearchablePdfPage(
            image: widget.args.pages[index].bytes,
            ocr: _results[index].copyWithText(
              _controllers[_results[index].pageIndex]!.text,
            ),
          ),
      ];
      final searchable = await const SearchablePdfService().build(pages);
      final text = pages
          .map((page) => page.ocr.text.trim())
          .where((value) => value.isNotEmpty)
          .join('\n\n');
      if (mounted) {
        context.push(
          '/tool-preview',
          extra: ToolOutputDraft(
            primary: ToolOutputPart(
              name: '${widget.args.baseName}-searchable.pdf',
              type: DocumentFileType.pdf,
              bytes: searchable,
            ),
            more: [
              ToolOutputPart(
                name: '${widget.args.baseName}-ocr.txt',
                type: DocumentFileType.unknown,
                bytes: Uint8List.fromList(utf8.encode(text)),
              ),
            ],
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        _message(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  void _message(
    String value, {
    AppAnnouncementKind kind = AppAnnouncementKind.info,
  }) {
    AppAnnouncementBar.show(context, message: value, kind: kind);
  }

  @override
  Widget build(BuildContext context) {
    final complete = _results.length == widget.args.pages.length && !_busy;
    final canRetry = !_busy && !complete;
    final copiedMessage = AppLocalizations.of(context).actionSucceeded;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).uiOfflineOCR),
        leading: BackButton(
          onPressed: () {
            _cancelRequested = true;
            context.pop();
          },
        ),
        actions: [
          if (!_busy)
            IconButton(
              onPressed: _copyAll,
              icon: const AppIconifyMaterial(Icons.copy_outlined),
              tooltip: AppLocalizations.of(context).uiCopyAllText,
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppLocalizations.of(context).language),
                const SizedBox(width: AppSpacing.md),
                DropdownButton<OcrLanguage>(
                  isExpanded: true,
                  value: _language,
                  onChanged: _busy
                      ? null
                      : (value) {
                          if (value == null) return;
                          setState(() => _language = value);
                          _runOcr();
                        },
                  items: [
                    DropdownMenuItem(
                      value: OcrLanguage.englishVietnamese,
                      child: Text(
                        '${AppLocalizations.of(context).englishLanguage} + ${AppLocalizations.of(context).vietnameseLanguage}',
                      ),
                    ),
                    DropdownMenuItem(
                      value: OcrLanguage.english,
                      child: Text(AppLocalizations.of(context).englishLanguage),
                    ),
                    DropdownMenuItem(
                      value: OcrLanguage.vietnamese,
                      child: Text(
                        AppLocalizations.of(context).vietnameseLanguage,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_progress != null) ...[
            const LinearProgressIndicator(),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Text(_progress!),
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton(
                    onPressed: _runOcr,
                    child: Text(AppLocalizations.of(context).retry),
                  ),
                ],
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(AppSpacing.md),
                itemCount: _results.length,
                itemBuilder: (context, index) {
                  final result = _results[index];
                  final controller = _controllers[result.pageIndex]!;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Page ${index + 1}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextField(
                            controller: controller,
                            minLines: 4,
                            maxLines: 12,
                            decoration: InputDecoration(
                              hintText: AppLocalizations.of(
                                context,
                              ).uiNoTextRecognizedOnThisPage,
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: controller.text),
                                  );
                                  if (mounted) {
                                    _message(
                                      copiedMessage,
                                      kind: AppAnnouncementKind.success,
                                    );
                                  }
                                },
                                icon: const AppIconifyMaterial(
                                  Icons.copy_outlined,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: FilledButton.icon(
            onPressed: _busy
                ? () => setState(() => _cancelRequested = true)
                : complete
                ? _export
                : canRetry
                ? _runOcr
                : null,
            icon: AppIconifyMaterial(
              _busy
                  ? Icons.stop_circle_outlined
                  : Icons.picture_as_pdf_outlined,
            ),
            label: Text(
              _busy
                  ? AppLocalizations.of(context).uiCancelProcessing
                  : complete
                  ? AppLocalizations.of(context).uiExportPDF
                  : AppLocalizations.of(context).retry,
            ),
          ),
        ),
      ),
    );
  }
}
