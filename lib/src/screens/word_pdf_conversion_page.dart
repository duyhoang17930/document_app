import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/src/web/offline_word_surface.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';

import '../l10n/word_localizations.dart';
import '../l10n/app_localizations.dart';
import '../services/word_pdf/word_pdf_codec.dart';
import '../services/word_pdf/word_pdf_progress.dart';
import '../services/word_pdf/word_pdf_task.dart';
import 'word_asset_icon.dart';
import 'word_ribbon.dart';
import 'word_ui_tokens.dart';
import 'tool_conversion_progress_page.dart';

/// Review one immutable DOCX before converting that same snapshot to PDF.
class WordPdfConversionPage<T> extends StatefulWidget {
  const WordPdfConversionPage({
    super.key,
    required this.fileName,
    required this.loadPreview,
    required this.task,
    required this.onClose,
  });

  final String fileName;
  final Future<Uint8List> Function() loadPreview;
  final WordPdfTask<T> task;
  final VoidCallback onClose;

  @override
  State<WordPdfConversionPage<T>> createState() =>
      _WordPdfConversionPageState<T>();
}

class _WordPdfConversionPageState<T> extends State<WordPdfConversionPage<T>> {
  final _nativeKey = GlobalKey<WordEditorSurfaceState>();
  OfflineWordController? _web;
  Widget? _preview;
  bool _loading = true, _failed = false, _started = false;
  bool _failureAnnounced = false;
  int _page = 1, _pages = 1;

  @override
  void initState() {
    super.initState();
    widget.task.addListener(_taskChanged);
    // Localization is available after the route's first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  void _taskChanged() {
    if (mounted) setState(() {});
    if (widget.task.value.stage != WordPdfStage.failed) {
      _failureAnnounced = false;
    }
    if (mounted &&
        widget.task.value.stage == WordPdfStage.failed &&
        !_failureAnnounced) {
      _failureAnnounced = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppAnnouncementBar.show(
          context,
          message: WordLocalizations.of(context).wordPdfFailedTitle,
          kind: AppAnnouncementKind.error,
        );
      });
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    _web?.removeListener(_webChanged);
    _web?.dispose();
    _web = null;
    setState(() {
      _loading = true;
      _failed = false;
      _preview = null;
    });
    try {
      final bytes = await widget.loadPreview();
      if (!mounted) return;
      await compute(validateWordPdfInput, bytes);
      if (!mounted) return;
      if (Platform.isAndroid || Platform.isIOS) {
        final controller = OfflineWordController(
          sourceBytes: bytes,
          initiallyEditing: false,
          languageCode: Localizations.localeOf(context).languageCode,
        );
        _web = controller;
        controller.addListener(_webChanged);
        _preview = OfflineWordSurface(bytes: bytes, controller: controller);
      } else {
        final package = await compute(validatedDocxPackage, bytes);
        if (!mounted) return;
        _preview = WordEditorSurface(
          key: _nativeKey,
          document: DocxDocument(package),
          readOnly: true,
          onDrawingLayout: (_) => _queuePageInfo(),
          onSelectionChanged: _queuePageInfo,
        );
      }
      if (mounted) setState(() => _loading = false);
      _queuePageInfo();
    } catch (_) {
      if (mounted) {
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  void _webChanged() {
    if (!mounted) return;
    final web = _web!;
    setState(() {
      _page = web.currentPage;
      _pages = web.pageCount;
      _failed = web.error != null;
    });
  }

  bool _pageInfoQueued = false;
  void _queuePageInfo() {
    if (_pageInfoQueued || !mounted || _started) return;
    _pageInfoQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pageInfoQueued = false;
      if (!mounted || _started) return;
      final info = _nativeKey.currentState?.getPageInfo();
      if (info != null &&
          (_page != info.currentPage || _pages != info.pageCount)) {
        setState(() {
          _page = info.currentPage;
          _pages = info.pageCount;
        });
      }
    });
  }

  void _start() {
    if (_started || _loading || _failed || (_web != null && !_web!.ready)) {
      return;
    }
    setState(() => _started = true);
    unawaited(widget.task.start());
  }

  void _back() {
    if (!_started || widget.task.value.stage == WordPdfStage.failed) {
      widget.onClose();
    } else {
      widget.task.cancel();
    }
  }

  @override
  void dispose() {
    widget.task.removeListener(_taskChanged);
    _web?.removeListener(_webChanged);
    _web?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = wordStrings(context);
    final labels = WordLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final background = Theme.of(context).brightness == Brightness.light
        ? const Color(0xFFF8F8F8)
        : colors.surface;
    final progress = widget.task.value;
    final failed = progress.stage == WordPdfStage.failed;
    final cancelling = progress.stage == WordPdfStage.cancelling;
    if (_started) {
      final failureDetail = switch (widget.task.error) {
        WordSnapshotFailure(:final phase) => labels.wordSaveFailureCode(phase),
        _ => null,
      };
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back();
        },
        child: ToolConversionProgressPage(
          title: failed
              ? strings.wordPdfFailedTitle
              : labels.wordPdfConversionTitle,
          fileName: widget.fileName,
          progressLabel: cancelling
              ? strings.wordPdfCancelPending
              : labels.wordPdfConversionHint,
          completed: progress.completedPages,
          total: progress.totalPages,
          pageCountLabel: progress.totalPages == null
              ? null
              : strings.wordPdfPagesProcessed(
                  progress.completedPages,
                  progress.totalPages!,
                ),
          cancelling: cancelling,
          onCancel: widget.task.cancel,
          strings: strings,
          failureMessage: failed
              ? widget.task.error is UnsupportedError
                    ? strings.wordPdfUnavailable
                    : strings.wordPdfFailed
              : null,
          failureDetail: failureDetail,
          onClose: widget.onClose,
          onRetry: widget.task.start,
        ),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        key: ValueKey(_started ? 'word-pdf-converting' : 'word-pdf-check'),
        backgroundColor: background,
        appBar: _started
            ? null
            : AppBar(
                backgroundColor: WordUi.blueColor(context),
                foregroundColor: Colors.white,
                elevation: 0,
                scrolledUnderElevation: 0,
                leading: AppBackButton(
                  tooltip: strings.wordBack,
                  onPressed: widget.onClose,
                  color: Colors.white,
                  iconSize: EditorGeometry.icon,
                ),
                titleSpacing: 0,
                title: Text(
                  widget.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: wordRibbonText.copyWith(
                    fontSize: 16,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
        body: _started
            ? SafeArea(
                child: Align(
                  alignment: const Alignment(0, .14),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ExcludeSemantics(
                            child: SvgPicture.asset(
                              'assets/icons/word_editor/toolbar/convert-word-pdf.svg',
                              width: 220,
                              height: 220,
                            ),
                          ),
                          const SizedBox(height: 28),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              failed
                                  ? strings.wordPdfFailedTitle
                                  : cancelling
                                  ? strings.wordPdfCancelling
                                  : labels.wordPdfConversionTitle,
                              textAlign: TextAlign.center,
                              style: wordRibbonText.copyWith(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            failed
                                ? widget.task.error is UnsupportedError
                                      ? strings.wordPdfUnavailable
                                      : strings.wordPdfFailed
                                : cancelling
                                ? strings.wordPdfCancelPending
                                : labels.wordPdfConversionHint,
                            textAlign: TextAlign.center,
                            style: wordRibbonText.copyWith(
                              fontSize: 13,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          if (widget.task.error case WordSnapshotFailure(
                            :final phase,
                          ))
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(labels.wordSaveFailureCode(phase)),
                            ),
                          const SizedBox(height: 16),
                          if (!failed)
                            SizedBox(
                              width: 230,
                              child: LinearProgressIndicator(
                                value: progress.fraction,
                                minHeight: 6,
                                borderRadius: BorderRadius.circular(8),
                                color: WordUi.active,
                                backgroundColor: WordUi.active.withValues(
                                  alpha: .12,
                                ),
                                semanticsLabel: strings.wordPdfProgressLabel,
                              ),
                            )
                          else
                            Wrap(
                              spacing: 12,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                OutlinedButton(
                                  onPressed: widget.onClose,
                                  child: Text(strings.close),
                                ),
                                FilledButton(
                                  onPressed: widget.task.start,
                                  child: Text(strings.retry),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            : Stack(
                children: [
                  Positioned.fill(
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : _failed
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  strings.wordPdfFailed,
                                  textAlign: TextAlign.center,
                                ),
                                TextButton(
                                  onPressed: _load,
                                  child: Text(strings.retry),
                                ),
                              ],
                            ),
                          )
                        : NotificationListener<ScrollNotification>(
                            onNotification: (_) {
                              _queuePageInfo();
                              return false;
                            },
                            child: _preview ?? const SizedBox.shrink(),
                          ),
                  ),
                  if (!_loading && !_failed)
                    Positioned(
                      top: 16,
                      left: 14,
                      child: Material(
                        color: Theme.of(context).brightness == Brightness.light
                            ? Colors.white
                            : colors.surface,
                        elevation: 3,
                        shadowColor: Colors.black.withValues(alpha: .08),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              WordAssetIcon(
                                'word_editor/view/page-counter',
                                size: 18,
                                color: colors.onSurface,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                labels.wordPageCounter(_page, _pages),
                                style: wordRibbonText.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
        bottomNavigationBar: _started
            ? failed
                  ? null
                  : SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TextButton(
                          onPressed: cancelling ? null : widget.task.cancel,
                          child: Text(
                            strings.wordPdfCancelAction,
                            style: TextStyle(color: colors.onSurfaceVariant),
                          ),
                        ),
                      ),
                    )
            : Material(
                color: Theme.of(context).brightness == Brightness.light
                    ? Colors.white
                    : colors.surface,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
                    child: FilledButton(
                      key: const ValueKey('word-pdf-confirm-convert'),
                      onPressed:
                          _loading || _failed || (_web != null && !_web!.ready)
                          ? null
                          : _start,
                      style: FilledButton.styleFrom(
                        backgroundColor: WordUi.active,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(54),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        textStyle: wordRibbonText.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(labels.wordConvertToPdf),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
