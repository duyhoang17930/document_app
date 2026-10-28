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
  const OcrReviewArgs({
    required this.pages,
    required this.baseName,
    this.initialResults = const [],
    this.sourcePdfBytes,
    this.initialLanguage,
  });

  final List<OcrImagePage> pages;
  final String baseName;
  final List<OcrPageResult> initialResults;
  final Uint8List? sourcePdfBytes;
  final OcrLanguage? initialLanguage;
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
  late OcrLanguage _language;
  bool _busy = false;
  bool _cancelRequested = false;
  String? _error;
  String? _progress;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _language = widget.args.initialLanguage ?? OcrLanguage.english;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      if (widget.args.initialLanguage != null) {
        _language = widget.args.initialLanguage!;
      } else {
        final isVi = Localizations.localeOf(context).languageCode == 'vi';
        _language = isVi ? OcrLanguage.englishVietnamese : OcrLanguage.english;
      }
      if (widget.args.initialResults.isNotEmpty) {
        _setResults(widget.args.initialResults);
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _runOcr();
        });
      }
    }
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
      if (mounted) setState(() => _setResults(results));
    } on OcrCancelled {
      // Keep the page available for retry without presenting cancellation as
      // a processing error.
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

  void _setResults(List<OcrPageResult> results) {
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
    _results = results;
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
    final preservesSource = widget.args.sourcePdfBytes != null;
    if (_results.isEmpty ||
        (!preservesSource && _results.length != widget.args.pages.length) ||
        _busy) {
      return;
    }
    try {
      final editedResults = [
        for (final result in _results)
          result.copyWithText(_controllers[result.pageIndex]!.text),
      ];
      final hasAccurateGeometry = editedResults.every(
        (result) => result.canCreateSearchablePdf,
      );
      late final Uint8List pdfBytes;
      late final String pdfSuffix;
      final source = widget.args.sourcePdfBytes;
      if (source != null) {
        pdfBytes = source;
        pdfSuffix = 'searchable';
      } else if (hasAccurateGeometry) {
        pdfBytes = await const SearchablePdfService().build([
          for (var index = 0; index < editedResults.length; index++)
            SearchablePdfPage(
              image: widget.args.pages[index].bytes,
              ocr: editedResults[index],
            ),
        ]);
        pdfSuffix = 'searchable';
      } else {
        // iOS' current Tesseract bridge exposes plain text but no hOCR boxes.
        // Preserve the scan and export TXT rather than claiming an inaccurate
        // invisible text layer is searchable.
        pdfBytes = await const DefaultImageToPdfService().convert([
          for (final page in widget.args.pages) page.bytes,
        ]);
        pdfSuffix = 'scan';
      }
      final text = editedResults
          .map((result) => result.text.trim())
          .where((value) => value.isNotEmpty)
          .join('\n\n');
      if (mounted) {
        context.push(
          '/tool-preview',
          extra: ToolOutputDraft(
            primary: ToolOutputPart(
              name: '${widget.args.baseName}-$pdfSuffix.pdf',
              type: DocumentFileType.pdf,
              bytes: pdfBytes,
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
    final l10n = AppLocalizations.of(context);
    final complete =
        _results.isNotEmpty &&
        (widget.args.sourcePdfBytes != null ||
            _results.length == widget.args.pages.length) &&
        !_busy;
    final canRetry = !_busy && !complete;
    final copiedMessage = l10n.actionSucceeded;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.uiOfflineOCR),
        leading: BackButton(
          onPressed: () {
            _cancelRequested = true;
            context.pop();
          },
        ),
        actions: [
          if (!_busy && _results.isNotEmpty)
            IconButton(
              onPressed: _copyAll,
              icon: const AppIconifyMaterial(Icons.copy_outlined),
              tooltip: l10n.uiCopyAllText,
            ),
        ],
      ),
      body: Column(
        children: [
          if (_progress != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .primaryContainer
                      .withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        _progress!,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_error != null)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 48,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FilledButton.tonal(
                        onPressed: _runOcr,
                        child: Text(l10n.retry),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.xl,
                ),
                itemCount: _results.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: AppSpacing.md),
                itemBuilder: (context, index) {
                  final result = _results[index];
                  final controller = _controllers[result.pageIndex]!;
                  return Card(
                    elevation: 0,
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: Theme.of(context)
                            .colorScheme
                            .outlineVariant
                            .withValues(alpha: 0.6),
                      ),
                    ),
                    color: Theme.of(context).colorScheme.brightness ==
                            Brightness.light
                        ? Colors.white
                        : Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.35),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    AppIconifyMaterial(
                                      Icons.description_outlined,
                                      size: 14,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Page ${index + 1}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      ),
                                    ),
                                    if (_results.length > 1) ...[
                                      Text(
                                        ' / ${_results.length}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary
                                              .withValues(alpha: 0.7),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              TextButton.icon(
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
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: AppIconifyMaterial(
                                  Icons.copy_outlined,
                                  size: 15,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                label: Text(
                                  l10n.editorCopy,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.brightness ==
                                      Brightness.light
                                  ? const Color(0xFFF8F9FA)
                                  : Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest
                                      .withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: TextField(
                              controller: controller,
                              readOnly: widget.args.sourcePdfBytes != null,
                              minLines: 4,
                              maxLines: 14,
                              style: TextStyle(
                                fontSize: 14.5,
                                height: 1.5,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                                hintText: l10n.uiNoTextRecognizedOnThisPage,
                                hintStyle: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant
                                      .withValues(alpha: 0.6),
                                  fontSize: 14,
                                ),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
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
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: _busy
                  ? () => setState(() => _cancelRequested = true)
                  : complete
                  ? _export
                  : canRetry
                  ? _runOcr
                  : null,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2588F8),
                foregroundColor: Colors.white,
                disabledBackgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                disabledForegroundColor:
                    Theme.of(context).colorScheme.onSurfaceVariant,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              icon: AppIconifyMaterial(
                _busy
                    ? Icons.stop_circle_outlined
                    : Icons.picture_as_pdf_outlined,
                size: 20,
                color: Colors.white,
              ),
              label: Text(
                _busy
                    ? l10n.uiCancelProcessing
                    : complete
                    ? l10n.uiExportPDF
                    : l10n.retry,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
