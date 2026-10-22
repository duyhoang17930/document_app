import 'package:flutter/material.dart';

import 'office_app_colors.dart';

abstract final class AppGradients {
  static LinearGradient background(BuildContext context) {
    final colors = OfficeAppColors.of(context);
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        colors.backgroundStart,
        Color.lerp(colors.backgroundStart, colors.card, .55)!,
        colors.backgroundEnd,
      ],
      stops: const [0, .48, 1],
    );
  }
}
