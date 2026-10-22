import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The supplied artwork includes whitespace in its 64px view boxes.
class WordAssetIcon extends StatelessWidget {
  const WordAssetIcon(
    this.asset, {
    super.key,
    this.size = 24,
    this.color,
    this.preserveColors = false,
  });

  final String asset;
  final double size;
  final Color? color;
  final bool preserveColors;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: OverflowBox(
        minWidth: 0,
        minHeight: 0,
        maxWidth: size * 1.5,
        maxHeight: size * 1.5,
        child: SvgPicture.asset(
          'assets/icons/$asset.svg',
          width: size * 1.5,
          height: size * 1.5,
          colorFilter: preserveColors
              ? null
              : ColorFilter.mode(
                  color ?? Theme.of(context).colorScheme.onSurface,
                  BlendMode.srcIn,
                ),
        ),
      ),
    ),
  );
}
