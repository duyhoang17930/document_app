import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pdf_document/pdf_document.dart' as reader;
import 'package:printing/printing.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';
import 'package:document_app/design_system/design_system.dart';

import '../l10n/word_localizations.dart';
import '../services/word_print_service.dart';
import '../services/word_print_settings.dart';
import 'word_asset_icon.dart';

part 'word_print_preview.dart';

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
  final source = reader.PdfDocument.open(bytes);
  if (source.pageCount == 0) throw const FormatException('Empty PDF');
  return [
    for (var i = 0; i < source.pageCount; i++)
      Size(source.page(i).mediaBox.width, source.page(i).mediaBox.height),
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
    this.service = const WordPrintService(),
    this.discoverPrinters = _discoverPrinters,
    this.raster = _rasterPage,
  }) : assert((pdf == null) != (preparePdf == null));

  final Uint8List? pdf;
  final Future<Uint8List> Function()? preparePdf;
  final String name;
  final WordPrintService service;
  final Future<WordPrinterList> Function() discoverPrinters;
  final WordPrintRaster raster;

  static Future<bool?> show(
    BuildContext context, {
    Uint8List? pdf,
    Future<Uint8List> Function()? preparePdf,
    required String name,
    required WordPrintService service,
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
        service: service,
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
    try {
      final bytes = widget.pdf ?? await widget.preparePdf!();
      if (kDebugMode) {
        debugPrint(
          '[WordPrintPreview] pdf-ready elapsedMs=${watch.elapsedMilliseconds}',
        );
      }
      if (!mounted) return;
      final sizes = await compute(_inspectPages, bytes);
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
    final watch = Stopwatch()..start();
    setState(() => _busy = true);
    try {
      final bytes = await compute(_preparePrint, (_pdf!, settings));
      if (kDebugMode) {
        debugPrint(
          '[WordPrintOutput] prepared elapsedMs=${watch.elapsedMilliseconds}',
        );
      }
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

  Widget _icon(String asset, String label, VoidCallback? action, {Key? key}) =>
      IconButton(
        key: key,
        tooltip: label,
        onPressed: action,
        icon: WordAssetIcon(
          'word_editor/$asset',
          size: 25,
          color: action == null ? const Color(0xFFBDBDC2) : _blue,
        ),
      );

  Widget _panelBody() => switch (_panel) {
    _Panel.options => _options(),
    _Panel.printers => _printerPanel(),
    _Panel.range => _rangePanel(),
    _Panel.paper => _paperPanel(),
    _Panel.layout => _layoutPanel(),
  };

  Widget _list(List<Widget> children) => ListView(
    key: ValueKey(_panel),
    padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
    children: children,
  );
  Widget _group(List<Widget> rows) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(11),
    ),
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0)
            const Padding(
              padding: EdgeInsets.only(left: 18),
              child: Divider(
                height: .5,
                thickness: .5,
                color: Color(0xFFD9D9DD),
              ),
            ),
          rows[i],
        ],
      ],
    ),
  );

  Widget _row(
    String label, {
    Widget? trailing,
    String? value,
    String? subtitle,
    VoidCallback? onTap,
    Key? key,
    bool chevron = false,
  }) => Material(
    color: Colors.transparent,
    child: InkWell(
      key: key,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: subtitle == null ? 29 : 43),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(label, style: const TextStyle(fontSize: 16)),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: const TextStyle(fontSize: 12, color: _gray),
                      ),
                  ],
                ),
              ),
              if (value != null)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: (MediaQuery.sizeOf(context).width - 72) * .72,
                  ),
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 16, color: _gray),
                  ),
                ),
              if (trailing != null) trailing,
              if (chevron)
                const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: WordAssetIcon(
                    'settings/chevron-right',
                    size: 13,
                    color: Color(0xFFBDBDC2),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _options() => _list([
    _group([
      _row(
        _t('Máy in', 'Printer'),
        key: const ValueKey('word-print-printer'),
        value:
            _printer?.name ??
            (_systemSelected
                ? _t('Hệ thống', 'System')
                : _t('Chưa chọn Máy in nào', 'No Printer Selected')),
        onTap: _findPrinters,
        chevron: true,
      ),
    ]),
    const SizedBox(height: 32),
    _group([
      _row(
        _t('Bản sao', 'Copies'),
        trailing: _stepper(
          'copies',
          settings.copies,
          '',
          1,
          99,
          1,
          (v) => settings.copies = v,
        ),
      ),
      _row(
        _t('Phạm vi', 'Range'),
        key: const ValueKey('word-print-range'),
        value: _rangeLabel,
        onTap: _showRange,
        chevron: true,
      ),
      _row(
        _t('Khổ giấy', 'Paper Size'),
        key: const ValueKey('word-print-paper'),
        value: _paperLabel(settings.paper),
        onTap: () => setState(() => _panel = _Panel.paper),
        chevron: true,
      ),
      _row(_t('Hướng', 'Orientation'), trailing: _orientation()),
      _row(
        _t('Định tỷ lệ', 'Scaling'),
        trailing: _stepper(
          'scale',
          settings.scale,
          '%',
          10,
          200,
          5,
          (v) => settings.scale = v,
        ),
      ),
    ]),
    const SizedBox(height: 32),
    _group([
      _row(
        _t('Bố cục', 'Layout'),
        key: const ValueKey('word-print-layout'),
        subtitle: settings.booklet
            ? _t('In dưới dạng sách nhỏ', 'Booklet')
            : '${settings.pagesPerSheet} ${_t('trang/tờ', 'pages/sheet')}',
        chevron: true,
        onTap: () => setState(() => _panel = _Panel.layout),
      ),
    ]),
  ]);

  Widget _stepper(
    String id,
    int value,
    String suffix,
    int min,
    int max,
    int step,
    void Function(int) change,
  ) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 68,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _background,
          border: Border.all(color: const Color(0xFFDDDDE1), width: .5),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text('$value$suffix', style: const TextStyle(fontSize: 17)),
      ),
      const SizedBox(width: 8),
      Container(
        height: 30,
        decoration: BoxDecoration(
          color: const Color(0xFFEEEEEF),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          children: [
            _stepButton(
              id,
              false,
              value > min
                  ? () => setState(() => change(math.max(min, value - step)))
                  : null,
            ),
            const SizedBox(
              height: 16,
              child: VerticalDivider(width: 1, thickness: .5),
            ),
            _stepButton(
              id,
              true,
              value < max
                  ? () => setState(() => change(math.min(max, value + step)))
                  : null,
            ),
          ],
        ),
      ),
    ],
  );

  Widget _stepButton(String id, bool plus, VoidCallback? action) => Semantics(
    button: true,
    label:
        '${plus ? _t('Tăng', 'Increase') : _t('Giảm', 'Decrease')} ${id == 'copies' ? _t('bản sao', 'copies') : _t('tỷ lệ', 'scale')}',
    child: InkWell(
      key: ValueKey('word-print-$id-${plus ? 'plus' : 'minus'}'),
      onTap: action,
      child: SizedBox(
        width: 41,
        height: 30,
        child: Center(
          child: WordAssetIcon(
            'word_editor/toolbar/print-${plus ? 'plus' : 'minus'}',
            size: 23,
            color: action == null ? _gray : Colors.black,
          ),
        ),
      ),
    ),
  );

  Widget _orientation() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        settings.landscape ? _t('Ngang', 'Landscape') : _t('Dọc', 'Portrait'),
        style: const TextStyle(fontSize: 15, color: _gray),
      ),
      const SizedBox(width: 8),
      Container(
        height: 30,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: const Color(0xFFEEEEEF),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          children: [
            for (final landscape in [false, true])
              Semantics(
                button: true,
                selected: settings.landscape == landscape,
                label: landscape
                    ? _t('Ngang', 'Landscape')
                    : _t('Dọc', 'Portrait'),
                child: InkWell(
                  key: ValueKey(
                    'word-print-${landscape ? 'landscape' : 'portrait'}',
                  ),
                  onTap: () => setState(() => settings.landscape = landscape),
                  child: Container(
                    width: 37,
                    height: 26,
                    decoration: BoxDecoration(
                      color: settings.landscape == landscape
                          ? Colors.white
                          : null,
                      borderRadius: BorderRadius.circular(5),
                      boxShadow: settings.landscape == landscape
                          ? [
                              const BoxShadow(
                                color: Color(0x22000000),
                                blurRadius: 2,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Center(
                      child: WordAssetIcon(
                        'word_editor/toolbar/print-${landscape ? 'landscape' : 'portrait'}',
                        size: 22,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _printerPanel() {
    if (_searching) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CupertinoActivityIndicator(radius: 14),
            const SizedBox(height: 12),
            Text(
              _t('Đang tìm kiếm máy in...', 'Searching for printers...'),
              style: const TextStyle(color: _gray, fontSize: 14),
            ),
          ],
        ),
      );
    }
    return _list([
      if (_printerError != null || _printers?.printers.isEmpty != false) ...[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 30),
          child: Text(
            _printerError ?? _t('Không tìm thấy máy in.', 'No printers found.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: _gray),
          ),
        ),
      ],
      if (_printers?.printers.isNotEmpty == true)
        _group([
          for (final printer in _printers!.printers)
            _row(
              printer.name,
              trailing: printer.url == _printer?.url ? _check() : null,
              onTap: () => setState(() {
                _printer = printer;
                _systemSelected = false;
                _panel = _Panel.options;
              }),
            ),
        ]),
      const SizedBox(height: 16),
      _group([
        _row(
          _printers?.nativePicker == true
              ? _t('Chọn máy in…', 'Choose Printer…')
              : _t('Chọn qua hệ thống', 'Choose via System'),
          key: const ValueKey('word-print-system-printer'),
          onTap: _chooseNativePrinter,
          chevron: true,
        ),
      ]),
      if (_printers?.nativePicker != true)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            _t(
              'Chọn máy in hoặc lưu PDF trong hộp thoại in của thiết bị sau khi nhấn In.',
              'Choose a printer or save a PDF in the device print dialog after tapping Print.',
            ),
            style: const TextStyle(color: _gray, fontSize: 12),
          ),
        ),
      TextButton(
        onPressed: _findPrinters,
        child: Text(_t('Tìm lại', 'Search Again')),
      ),
    ]);
  }

  Widget _check() => const WordAssetIcon(
    'word_editor/toolbar/topbar-check',
    size: 22,
    color: _blue,
  );
  String _paperLabel(WordPrintPaper paper) => paper == WordPrintPaper.tabloid
      ? _t('Báo khổ nhỏ', 'Tabloid')
      : paper.label;
  Widget _paperPanel() => _list([
    _group([
      for (final paper in WordPrintPaper.values)
        _row(
          _paperLabel(paper),
          trailing: settings.paper == paper ? _check() : null,
          onTap: () => setState(() => settings.paper = paper),
        ),
    ]),
  ]);

  Widget _rangePanel() => _list([
    _group([
      _row(
        _t('Tất cả trang', 'All Pages'),
        key: const ValueKey('word-print-all-pages'),
        trailing: settings.allPages ? _check() : null,
        onTap: () => setState(() {
          settings.allPages = true;
          settings.excluded.clear();
        }),
      ),
      _row(
        _rangeLabel,
        key: const ValueKey('word-print-custom-range'),
        trailing: !settings.allPages ? _check() : null,
        onTap: () => setState(() => settings.allPages = false),
      ),
    ]),
    const SizedBox(height: 35),
    SizedBox(
      height: 180,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _wheel(true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(_t('đến', 'to'), style: const TextStyle(fontSize: 21)),
          ),
          _wheel(false),
        ],
      ),
    ),
  ]);

  void _showRange() {
    _firstWheel?.dispose();
    _lastWheel?.dispose();
    _firstWheel = FixedExtentScrollController(
      initialItem: settings.firstPage - 1,
    );
    _lastWheel = FixedExtentScrollController(
      initialItem: settings.lastPage - 1,
    );
    setState(() => _panel = _Panel.range);
  }

  Widget _wheel(bool first) => SizedBox(
    width: 65,
    child: CupertinoPicker(
      key: ValueKey('word-print-range-${first ? 'first' : 'last'}'),
      scrollController: first ? _firstWheel : _lastWheel,
      itemExtent: 32,
      onSelectedItemChanged: (index) => setState(() {
        settings.allPages = false;
        if (first) {
          settings.firstPage = index + 1;
          settings.lastPage = math.max(settings.firstPage, settings.lastPage);
        } else {
          settings.lastPage = index + 1;
          settings.firstPage = math.min(settings.firstPage, settings.lastPage);
        }
        if (first &&
            _lastWheel!.hasClients &&
            _lastWheel!.selectedItem != settings.lastPage - 1) {
          _lastWheel!.jumpToItem(settings.lastPage - 1);
        } else if (!first &&
            _firstWheel!.hasClients &&
            _firstWheel!.selectedItem != settings.firstPage - 1) {
          _firstWheel!.jumpToItem(settings.firstPage - 1);
        }
      }),
      children: [
        for (var p = 1; p <= _count; p++)
          Center(child: Text('$p', style: const TextStyle(fontSize: 24))),
      ],
    ),
  );

  String _borderLabel(WordPrintBorder border) => switch (border) {
    WordPrintBorder.none => _t('Không có', 'None'),
    WordPrintBorder.singleThin => _t('Một đường mảnh', 'Single Hairline'),
    WordPrintBorder.singleThick => _t(
      'Một đường thẳng nhỏ',
      'Single Thin Line',
    ),
    WordPrintBorder.doubleThin => _t('Hai đường mảnh', 'Double Hairline'),
    WordPrintBorder.doubleThick => _t(
      'Hai đường thẳng nhỏ',
      'Double Thin Line',
    ),
  };

  Widget _layoutPanel() => _list([
    _group([
      _row(
        _t('Số trang/tờ', 'Pages per Sheet'),
        trailing: _menu<int>(
          'pages-per-sheet',
          settings.booklet ? 0 : settings.pagesPerSheet,
          {
            for (final n in [1, 2, 4, 6, 9, 16]) n: '$n',
            0: _t('In dưới dạng sách nhỏ', 'Booklet'),
          },
          (n) {
            settings.booklet = n == 0;
            if (n > 0) settings.pagesPerSheet = n;
          },
        ),
      ),
    ]),
    const SizedBox(height: 32),
    _group([
      _row(
        _t('Viền', 'Border'),
        trailing: _menu<WordPrintBorder>('border', settings.border, {
          for (final b in WordPrintBorder.values) b: _borderLabel(b),
        }, (b) => settings.border = b),
      ),
      _row(
        _t('Lật ngang', 'Flip Horizontally'),
        trailing: Transform.scale(
          scale: .85,
          alignment: Alignment.centerRight,
          child: CupertinoSwitch(
            key: const ValueKey('word-print-flip'),
            value: settings.flip,
            activeTrackColor: _blue,
            onChanged: (v) => setState(() => settings.flip = v),
          ),
        ),
      ),
    ]),
  ]);

  Widget _menu<T>(
    String id,
    T value,
    Map<T, String> options,
    void Function(T) update,
  ) => PopupMenuButton<T>(
    key: ValueKey('word-print-$id'),
    initialValue: value,
    color: const Color(0xFFF7F7F9),
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    onSelected: (v) => setState(() => update(v)),
    itemBuilder: (_) => [
      for (final entry in options.entries)
        PopupMenuItem<T>(
          value: entry.key,
          height: 42,
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: value == entry.key
                    ? const WordAssetIcon(
                        'word_editor/toolbar/topbar-check',
                        size: 17,
                        color: Colors.black,
                      )
                    : null,
              ),
              Flexible(
                child: Text(entry.value, style: const TextStyle(fontSize: 16)),
              ),
            ],
          ),
        ),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            options[value]!,
            style: const TextStyle(color: _gray, fontSize: 16),
          ),
          const WordAssetIcon(
            'word_editor/toolbar/topbar-mode-chevron',
            size: 16,
            color: _gray,
          ),
        ],
      ),
    ),
  );
}
