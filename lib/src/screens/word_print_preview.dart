part of 'word_print_sheet.dart';

class _WordPrintPreview extends StatelessWidget {
  const _WordPrintPreview({
    required this.settings,
    required this.sizes,
    required this.image,
    required this.pageLabel,
    required this.onToggle,
    required this.retryLabel,
    required this.onRetry,
  });
  final WordPrintSettings settings;
  final List<Size> sizes;
  final Future<Uint8List> Function(int) image;
  final String Function(List<int?>) pageLabel;
  final void Function(List<int?>) onToggle;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    // Multi-page sheets show the exact selected-page grouping used for output.
    // Keep excluded pages at the end so they can still be selected again.
    final sheets = settings.pagesPerSheet == 1 && !settings.booklet
        ? settings.sheets(sizes.length, includeExcluded: true)
        : [
            ...settings.sheets(sizes.length),
            for (final p in settings.pages(sizes.length, includeExcluded: true))
              if (settings.excluded.contains(p + 1)) <int?>[p],
          ];
    return Container(
      key: const ValueKey('word-print-preview'),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFC6C5CB), width: .5)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.maxHeight - 25;
          final width = math.min(
            height * settings.sheetSize.aspectRatio,
            constraints.maxWidth * .88,
          );
          return ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(20, 15, 20, 10),
            itemCount: sheets.length,
            itemBuilder: (context, index) {
              final sheet = sheets[index];
              final selected = sheet.whereType<int>().any(
                (p) => !settings.excluded.contains(p + 1),
              );
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: SizedBox(
                  width: width,
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: settings.sheetSize.aspectRatio,
                      child: Container(
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x18000000),
                              blurRadius: 5,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Stack(
                          children: [
                            Positioned.fill(child: _sheet(sheet)),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 12,
                              child: Center(
                                child: Semantics(
                                  button: true,
                                  selected: selected,
                                  child: GestureDetector(
                                    key: ValueKey(
                                      'word-print-preview-select-$index',
                                    ),
                                    onTap: () => onToggle(sheet),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xEEEFEFF0),
                                        borderRadius: BorderRadius.circular(25),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 19,
                                            height: 19,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: selected
                                                  ? _blue
                                                  : Colors.white,
                                              border: selected
                                                  ? null
                                                  : Border.all(color: _gray),
                                            ),
                                            child: selected
                                                ? const Center(
                                                    child: WordAssetIcon(
                                                      'word_editor/toolbar/topbar-check',
                                                      size: 13,
                                                      color: Colors.white,
                                                    ),
                                                  )
                                                : null,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            pageLabel(sheet),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFF555559),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _sheet(List<int?> pages) {
    final (columns, rows) = settings.grid;
    return Column(
      children: [
        for (var row = 0; row < rows; row++)
          Expanded(
            child: Row(
              children: [
                for (var column = 0; column < columns; column++)
                  Expanded(
                    child: _cell(
                      row * columns + column < pages.length
                          ? pages[row * columns + column]
                          : null,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(int? index) {
    if (index == null) return const SizedBox.expand();
    final rotate =
        settings.landscape &&
        !settings.booklet &&
        settings.pagesPerSheet == 1 &&
        sizes[index].height > sizes[index].width;
    final thick =
        settings.border == WordPrintBorder.singleThick ||
        settings.border == WordPrintBorder.doubleThick;
    final doubled =
        settings.border == WordPrintBorder.doubleThin ||
        settings.border == WordPrintBorder.doubleThick;
    final stroke = Border.all(color: Colors.black, width: thick ? .8 : .3);
    Widget content = FutureBuilder<Uint8List>(
      future: image(index),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: onRetry,
              child: Text(retryLabel, style: const TextStyle(fontSize: 11)),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CupertinoActivityIndicator(radius: 8));
        }
        Widget picture = Image.memory(
          snapshot.data!,
          fit: BoxFit.contain,
          gaplessPlayback: true,
        );
        if (rotate) picture = RotatedBox(quarterTurns: 3, child: picture);
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(settings.flip ? -1 : 1, 1, 1),
          child: Transform.scale(
            scale: settings.scale / 100,
            child: SizedBox.expand(child: picture),
          ),
        );
      },
    );
    content = ClipRect(child: content);
    if (settings.border != WordPrintBorder.none) {
      content = Container(
        margin: const EdgeInsets.all(1),
        decoration: BoxDecoration(border: stroke),
        padding: EdgeInsets.all(doubled ? 1 : 0),
        child: doubled
            ? DecoratedBox(
                decoration: BoxDecoration(border: stroke),
                child: content,
              )
            : content,
      );
    }
    return Opacity(
      opacity: settings.excluded.contains(index + 1) ? .35 : 1,
      child: content,
    );
  }
}
