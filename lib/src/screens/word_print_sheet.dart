import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';
import 'package:document_app/design_system/design_system.dart';

import '../l10n/word_localizations.dart';
import '../services/word_print_service.dart';
import '../services/word_pdf/word_pdf_codec.dart';
import '../services/word_print_settings.dart';
import 'word_asset_icon.dart';

part 'word_print_preview.dart';
part 'word_print_panels.dart';

const _blue = Color(0xFF009AFF);
const _background = Color(0xFFF2F1F7);
const _gray = Color(0xFF8E8E93);

typedef WordPrintRaster = Future<Uint8List> Function(Uint8List bytes, int page);

Future<bool>? _wordRasterCapability;

Future<bool> _canRasterWordPdf() =>
    _wordRasterCapability ??= Printing.info().then((info) => info.canRaster);

class WordPrinterList {
  const WordPrinterList({this.printers = const [], this.nativePicker = false});
  final List<Printer> printers;
  final bool nativePicker;
}

Future<WordPrinterList> _discoverPrinters() async {
  final info = await Printing.info();
  return WordPrinterList(
    printers: info.canListPrinters ? await Printing.listPrinters() : const [],
    nativePicker: info.directPrint && !info.canListPrinters,
  );
}

Future<Uint8List> _rasterPage(Uint8List bytes, int page) async {
  final watch = Stopwatch()..start();
  if (!await _canRasterWordPdf()) {
    throw UnsupportedError('PDF preview is unavailable');
  }
  final raster = await Printing.raster(
    bytes,
    pages: [page],
    dpi: 48,
  ).first.timeout(const Duration(seconds: 15));
  final png = await raster.toPng();
  if (kDebugMode) {
    debugPrint(
      '[WordPrintPreview] raster page=$page elapsedMs=${watch.elapsedMilliseconds}',
    );
  }
  return png;
}

List<Size> _inspectPages(Uint8List bytes) {
  return [
    for (final (width, height) in inspectWordPdfPages(bytes))
      Size(width, height),
  ];
}

Future<Uint8List> _preparePrint((Uint8List, WordPrintSettings) job) =>
    buildWordPrintPdf(job.$1, job.$2);

enum _Panel { options, printers, range, paper, layout }

/// Print controls and page previews share one snapshot, including unsaved edits.
class WordPrintSheet extends StatefulWidget {
  const WordPrintSheet({
    super.key,
    this.pdf,
    this.preparePdf,
    required this.name,
    this.correlationId,
    this.service = const WordPrintService(),
    this.discoverPrinters = _discoverPrinters,
    this.raster = _rasterPage,
  }) : assert((pdf == null) != (preparePdf == null));

  final Uint8List? pdf;
  final Future<Uint8List> Function()? preparePdf;
  final String name;
  final String? correlationId;
  final WordPrintService service;
  final Future<WordPrinterList> Function() discoverPrinters;
  final WordPrintRaster raster;

  static Future<bool?> show(
    BuildContext context, {
    Uint8List? pdf,
    Future<Uint8List> Function()? preparePdf,
    required String name,
    String? correlationId,
    required WordPrintService service,
    Future<WordPrinterList> Function() discoverPrinters = _discoverPrinters,
  }) => showModalBottomSheet<bool>(
    context: context,
    sheetAnimationStyle: AppMotion.sheet(context),
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _background,
    barrierColor: Colors.black54,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
    ),
    builder: (context) => FractionallySizedBox(
      heightFactor: .96,
      child: WordPrintSheet(
        pdf: pdf,
        preparePdf: preparePdf,
        name: name,
        correlationId: correlationId,
        service: service,
        discoverPrinters: discoverPrinters,
      ),
    ),
  );

  @override
  State<WordPrintSheet> createState() => _WordPrintSheetState();
}

class _WordPrintSheetState extends State<WordPrintSheet> {
  final settings = WordPrintSettings();
  final _images = <int, Future<Uint8List>>{};
  _Panel _panel = _Panel.options;
  List<Size>? _sizes;
  Uint8List? _pdf;
  Object? _loadError;
  Printer? _printer;
  WordPrinterList? _printers;
  bool _systemSelected = false, _searching = false, _busy = false;
  String? _printerError;
  int _discovery = 0;
  FixedExtentScrollController? _firstWheel, _lastWheel;

  String _t(String vi, String en) =>
      Localizations.localeOf(context).languageCode == 'vi' ? vi : en;
  int get _count => _sizes?.length ?? 0;
  String get _rangeLabel =>
      '${_t('Trang', 'Pages')} ${settings.allPages ? 1 : settings.firstPage}-${settings.allPages ? _count : settings.lastPage}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loadError != null) setState(() => _loadError = null);
    final watch = Stopwatch()..start();
    final id = widget.correlationId ?? 'unlinked';
    debugPrint('[WordPrintFlow] id=$id phase=preview_pdf_prepare_start');
    try {
      final bytes = widget.pdf ?? await widget.preparePdf!();
      debugPrint(
        '[WordPrintFlow] id=$id phase=preview_pdf_ready ms=${watch.elapsedMilliseconds} bytes=${bytes.lengthInBytes}',
      );
      if (kDebugMode) {
        debugPrint(
          '[WordPrintPreview] pdf-ready elapsedMs=${watch.elapsedMilliseconds}',
        );
      }
      if (!mounted) return;
      final sizes = await compute(_inspectPages, bytes);
      debugPrint(
        '[WordPrintFlow] id=$id phase=preview_pdf_inspected ms=${watch.elapsedMilliseconds} pages=${sizes.length}',
      );
      if (kDebugMode) {
        debugPrint(
          '[WordPrintPreview] inspected pages=${sizes.length} elapsedMs=${watch.elapsedMilliseconds}',
        );
      }
      if (!mounted) return;
      setState(() {
        _sizes = sizes;
        _pdf = bytes;
        settings.lastPage = sizes.length;
        _firstWheel = FixedExtentScrollController();
        _lastWheel = FixedExtentScrollController(initialItem: sizes.length - 1);
      });
    } catch (error) {
      if (mounted) {
        setState(() => _loadError = error);
        AppAnnouncementBar.show(
          context,
          message: _t('Không thể mở tài liệu.', 'Could not open document.'),
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  @override
  void dispose() {
    _firstWheel?.dispose();
    _lastWheel?.dispose();
    super.dispose();
  }

  Widget _preview() => _WordPrintPreview(
    settings: settings,
    sizes: _sizes!,
    image: (p) => _images.putIfAbsent(p, () => widget.raster(_pdf!, p)),
    pageLabel: (sheet) {
      final pages = sheet.whereType<int>().map((p) => p + 1).toList();
      final label = pages.length > 2
          ? '${pages.first}…${pages.last}'
          : pages.join(', ');
      return '${_t('Trang', 'Page')} $label/$_count';
    },
    retryLabel: _t('Thử lại', 'Retry'),
    onRetry: () => setState(() => _images.clear()),
    onToggle: (sheet) => setState(() {
      final selected = sheet.whereType<int>().any(
        (p) => !settings.excluded.contains(p + 1),
      );
      for (final p in sheet.whereType<int>()) {
        if (selected) {
          settings.excluded.add(p + 1);
        } else {
          settings.excluded.remove(p + 1);
        }
      }
    }),
  );

  Future<void> _findPrinters() async {
    final attempt = ++_discovery;
    setState(() {
      _panel = _Panel.printers;
      _searching = true;
      _printerError = null;
    });
    try {
      final printers = await widget.discoverPrinters().timeout(
        const Duration(seconds: 10),
      );
      if (mounted && attempt == _discovery) {
        setState(() => _printers = printers);
      }
    } catch (_) {
      if (mounted && attempt == _discovery) {
        AppAnnouncementBar.show(
          context,
          message: _t('Lỗi máy in.', 'Printer error.'),
          kind: AppAnnouncementKind.error,
        );
        setState(
          () => _printerError = _t(
            'Không thể tìm máy in trên thiết bị này.',
            'Could not discover printers on this device.',
          ),
        );
      }
    } finally {
      if (mounted && attempt == _discovery) setState(() => _searching = false);
    }
  }

  Future<void> _chooseNativePrinter() async {
    if (_printers?.nativePicker == true) {
      try {
        final printer = await Printing.pickPrinter(context: context);
        if (!mounted || printer == null) return;
        setState(() {
          _printer = printer;
          _systemSelected = false;
          _panel = _Panel.options;
        });
      } catch (_) {
        if (mounted) {
          AppAnnouncementBar.show(
            context,
            message: _t('Lỗi máy in.', 'Printer error.'),
            kind: AppAnnouncementKind.error,
          );
          setState(
            () => _printerError = _t(
              'Không thể mở bộ chọn máy in.',
              'Could not open the printer picker.',
            ),
          );
        }
      }
    } else {
      setState(() {
        _printer = null;
        _systemSelected = true;
        _panel = _Panel.options;
      });
    }
  }

  Future<void> _output({bool share = false}) async {
    if (_busy || settings.pages(_count).isEmpty) return;
    final traceId =
        widget.correlationId ?? '${DateTime.now().microsecondsSinceEpoch}';
    final watch = Stopwatch()..start();
    debugPrint('[WordPrintFlow] id=$traceId phase=print_button_tap');
    setState(() => _busy = true);
    try {
      final bytes = await compute(_preparePrint, (_pdf!, settings));
      debugPrint(
        '[WordPrintFlow] id=$traceId phase=print_pdf_prepared ms=${watch.elapsedMilliseconds} bytes=${bytes.lengthInBytes}',
      );
      if (kDebugMode) {
        debugPrint(
          '[WordPrintOutput] prepared elapsedMs=${watch.elapsedMilliseconds}',
        );
      }
      debugPrint(
        '[WordPrintFlow] id=$traceId phase=print_action_return ms=${watch.elapsedMilliseconds}',
      );
      if (!mounted) return;
      if (share) {
        await Printing.sharePdf(
          bytes: bytes,
          filename: '${widget.name.replaceFirst(RegExp(r'\.[^.]+$'), '')}.pdf',
        );
      } else {
        final sent = await widget.service.print(
          bytes,
          widget.name,
          printer: _printer,
          correlationId: traceId,
        );
        if (mounted) Navigator.pop(context, sent);
      }
      if (kDebugMode) {
        debugPrint(
          '[WordPrintOutput] dispatched elapsedMs=${watch.elapsedMilliseconds}',
        );
      }
    } catch (_) {
      if (mounted) {
        AppAnnouncementBar.show(
          context,
          message: _t(
            'Không thể chuẩn bị bản in. Vui lòng thử lại.',
            'Could not prepare the print job. Please retry.',
          ),
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (_panel) {
      _Panel.options => _t('Tùy chọn', 'Options'),
      _Panel.printers => _t('Máy in', 'Printer'),
      _Panel.range => _t('Phạm vi trang', 'Page Range'),
      _Panel.paper => _t('Khổ giấy', 'Paper Size'),
      _Panel.layout => _t('Bố cục', 'Layout'),
    };
    return PopScope(
      canPop: !_busy && _panel == _Panel.options,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) setState(() => _panel = _Panel.options);
      },
      child: Theme(
        data: Theme.of(context).copyWith(
          textTheme: Theme.of(context).textTheme.apply(
            fontFamily: 'SFProText',
            bodyColor: Colors.black,
            displayColor: Colors.black,
          ),
          colorScheme: ColorScheme.fromSeed(
            seedColor: _blue,
            brightness: Brightness.light,
          ),
        ),
        child: Material(
          key: const ValueKey('word-print-sheet'),
          color: _background,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 62,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontFamily: 'SFProText',
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Positioned(
                        left: 4,
                        child: _panel == _Panel.options
                            ? _icon(
                                'toolbar/print-close',
                                _t('Đóng', 'Close'),
                                _busy ? null : () => Navigator.pop(context),
                              )
                            : TextButton(
                                key: const ValueKey('word-print-back'),
                                onPressed: _busy
                                    ? null
                                    : () => setState(
                                        () => _panel = _Panel.options,
                                      ),
                                style: TextButton.styleFrom(
                                  foregroundColor: _blue,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const RotatedBox(
                                      quarterTurns: 2,
                                      child: WordAssetIcon(
                                        'settings/chevron-right',
                                        size: 19,
                                        color: _blue,
                                      ),
                                    ),
                                    if (MediaQuery.sizeOf(context).width >= 360)
                                      Text(
                                        _t('Tùy chọn', 'Options'),
                                        style: const TextStyle(fontSize: 16),
                                      ),
                                  ],
                                ),
                              ),
                      ),
                      if (_panel == _Panel.options || _panel == _Panel.layout)
                        Positioned(
                          right: 6,
                          child: Row(
                            children: [
                              _icon(
                                'menu/menu-share',
                                _t('Chia sẻ', 'Share'),
                                _busy ||
                                        _sizes == null ||
                                        settings.pages(_count).isEmpty
                                    ? null
                                    : () => _output(share: true),
                              ),
                              _busy
                                  ? const SizedBox(
                                      width: 42,
                                      height: 42,
                                      child: Center(
                                        child: CupertinoActivityIndicator(),
                                      ),
                                    )
                                  : _icon(
                                      'menu/menu-print',
                                      _t('In', 'Print'),
                                      _sizes != null &&
                                              (_printer != null ||
                                                  _systemSelected) &&
                                              settings.pages(_count).isNotEmpty
                                          ? () => _output()
                                          : null,
                                      key: const ValueKey('word-print-submit'),
                                    ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: _sizes == null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_loadError == null) ...[
                                  const CupertinoActivityIndicator(),
                                  const SizedBox(height: 12),
                                  Text(
                                    _t(
                                      'Đang chuẩn bị bản in…',
                                      'Preparing print preview…',
                                    ),
                                  ),
                                ] else ...[
                                  Text(
                                    _t(
                                      'Không thể chuẩn bị bản in. Vui lòng thử lại.',
                                      'Could not prepare the print preview. Please try again.',
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  if (_loadError case WordSnapshotFailure(
                                    :final phase,
                                  ))
                                    Text(
                                      WordLocalizations.of(
                                        context,
                                      ).wordSaveFailureCode(phase),
                                    ),
                                  TextButton(
                                    onPressed: _load,
                                    child: Text(_t('Thử lại', 'Try again')),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      : AbsorbPointer(
                          absorbing: _busy,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final previewHeight =
                                  (constraints.maxHeight * .36).clamp(
                                    150.0,
                                    300.0,
                                  );
                              return Column(
                                children: [
                                  Expanded(child: _panelBody()),
                                  SizedBox(
                                    height: previewHeight,
                                    child: _preview(),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
