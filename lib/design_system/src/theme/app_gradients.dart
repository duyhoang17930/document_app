import 'package:flutter/material.dart';

import 'office_app_colors.dart';

abstract final class AppGradients {
  static LinearGradient background(BuildContext context) {
    final colors = OfficeAppColors.of(context);
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [colors.backgroundStart, colors.backgroundEnd],
    );
  }
}
