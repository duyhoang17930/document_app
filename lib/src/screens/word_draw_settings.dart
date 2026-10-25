import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../l10n/word_localizations.dart';
import 'word_ribbon.dart';
import 'word_ui_tokens.dart';

class WordDrawSettings extends StatefulWidget {
  const WordDrawSettings({
    super.key,
    required this.color,
    required this.width,
    required this.onColor,
    required this.onWidth,
  });
  final Color color;
  final double width;
  final ValueChanged<Color> onColor;
  final ValueChanged<double> onWidth;
  @override
  State<WordDrawSettings> createState() => _WordDrawSettingsState();
}

class _WordDrawSettingsState extends State<WordDrawSettings> {
  late Color _color = widget.color;
  late double _width = widget.width.clamp(1, 12);
  bool _custom = false;
  void _select(Color color) {
    setState(() => _color = color);
    widget.onColor(color);
  }

  @override
  Widget build(BuildContext context) {
    final s = WordLocalizations.of(context);
    const colors = [
      Color(0xFFFF5757),
      Color(0xFFF4C20C),
      Color(0xFF83CA2E),
      Color(0xFF5266F3),
      Colors.black,
    ];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE1E1E1),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              wordStrings(context).wordDraw,
              textAlign: TextAlign.center,
              style: wordRibbonText.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 18),
            Container(
              height: 88,
              decoration: BoxDecoration(
                color: const Color(0xFFF8F8F8),
                borderRadius: BorderRadius.circular(18),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: CustomPaint(painter: _StrokePreview(_color, _width)),
            ),
            const SizedBox(height: 18),
            Text(
              s.wordDrawColors.toUpperCase(),
              style: wordRibbonText.copyWith(
                color: const Color(0xFFB5B5B5),
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final color in colors)
                  Semantics(
                    selected: color == _color,
                    child: InkWell(
                      key: ValueKey('word-draw-color-${color.toARGB32()}'),
                      onTap: () => _select(color),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color == _color
                                ? WordUi.activeColor(context)
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                Tooltip(
                  message: s.wordCustomColor,
                  child: InkWell(
                    key: const ValueKey('word-draw-custom-color'),
                    onTap: () => setState(() => _custom = !_custom),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(
                          colors: [
                            Colors.red,
                            Colors.purple,
                            Colors.blue,
                            Colors.cyan,
                            Colors.green,
                            Colors.yellow,
                            Colors.red,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_custom)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var hue = 0; hue < 360; hue += 30)
                      for (final saturation in [.4, 1.0])
                        InkWell(
                          onTap: () => _select(
                            HSVColor.fromAHSV(
                              1,
                              hue.toDouble(),
                              saturation,
                              1,
                            ).toColor(),
                          ),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: HSVColor.fromAHSV(
                                1,
                                hue.toDouble(),
                                saturation,
                                1,
                              ).toColor(),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            const SizedBox(height: 22),
            Text(
              s.wordDrawThickness.toUpperCase(),
              style: wordRibbonText.copyWith(
                color: const Color(0xFFB5B5B5),
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 12,
                        elevation: 3,
                      ),
                      tickMarkShape: SliderTickMarkShape.noTickMark,
                      overlayShape: SliderComponentShape.noOverlay,
                    ),
                    child: Slider(
                      key: const ValueKey('word-draw-width'),
                      value: _width,
                      min: 1,
                      max: 12,
                      divisions: 22,
                      activeColor: WordUi.activeColor(context),
                      inactiveColor: const Color(0xFFE4E4E4),
                      thumbColor: Colors.white,
                      onChanged: (value) {
                        setState(() => _width = value);
                        widget.onWidth(value);
                      },
                    ),
                  ),
                ),
                SizedBox(
                  width: 50,
                  child: Text(
                    '${_width == _width.roundToDouble() ? _width.toInt() : _width.toStringAsFixed(1)} pt',
                    textAlign: TextAlign.right,
                    style: wordRibbonText.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StrokePreview extends CustomPainter {
  const _StrokePreview(this.color, this.width);
  final Color color;
  final double width;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    for (var i = 0; i <= 100; i++) {
      final x = size.width * i / 100;
      final y =
          size.height * .5 - math.sin(i / 100 * math.pi * 2) * size.height * .2;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = width
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_StrokePreview oldDelegate) =>
      color != oldDelegate.color || width != oldDelegate.width;
}
