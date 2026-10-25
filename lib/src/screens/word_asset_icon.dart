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
    this.preserveLightColors = false,
    this.fitToBounds = false,
  });

  final String asset;
  final double size;
  final Color? color;
  final bool preserveColors;
  final bool preserveLightColors;
  final bool fitToBounds;

  @override
  Widget build(BuildContext context) {
    final icon = SvgPicture.asset(
      'assets/icons/$asset.svg',
      width: size * (fitToBounds ? 1 : 1.5),
      height: size * (fitToBounds ? 1 : 1.5),
      // SVG files carry the iOS-style gray/blue palette. Only apply a
      // filter when a caller explicitly requests a tint (for example,
      // the white icons on the blue editor header).
      colorFilter: preserveColors || preserveLightColors || color == null
          ? null
          : ColorFilter.mode(color!, BlendMode.srcIn),
      colorMapper: preserveLightColors && color != null
          ? _EditorIconColorMapper(color!)
          : null,
    );
    return ExcludeSemantics(
      child: fitToBounds
          ? SizedBox.square(dimension: size, child: icon)
          : SizedBox.square(
              dimension: size,
              child: OverflowBox(
                minWidth: 0,
                minHeight: 0,
                maxWidth: size * 1.5,
                maxHeight: size * 1.5,
                child: icon,
              ),
            ),
    );
  }
}

/// Tints the dark artwork while keeping light fills used to cut out or soften
/// the icon. A srcIn filter would recolor those fills and make the icon look
/// like a solid block.
class _EditorIconColorMapper extends ColorMapper {
  const _EditorIconColorMapper(this.foreground);

  final Color foreground;

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) {
    final alpha = (color.a * 255.0).round() & 0xff;
    if (alpha == 0 || color.computeLuminance() > .72) return color;
    return Color.fromARGB(
      alpha,
      (foreground.r * 255.0).round() & 0xff,
      (foreground.g * 255.0).round() & 0xff,
      (foreground.b * 255.0).round() & 0xff,
    );
  }
}
