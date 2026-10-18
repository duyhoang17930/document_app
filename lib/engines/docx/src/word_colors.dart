import 'package:flutter/material.dart';

/// Word ST_HighlightColor values, also used by the native palette/toolbar.
Color? wordHighlightColor(String? value) {
  const colors = {
    'black': 0xFF000000,
    'blue': 0xFF0000FF,
    'cyan': 0xFF00FFFF,
    'green': 0xFF00FF00,
    'magenta': 0xFFFF00FF,
    'red': 0xFFFF0000,
    'yellow': 0xFFFFFF00,
    'white': 0xFFFFFFFF,
    'darkBlue': 0xFF000080,
    'darkCyan': 0xFF008080,
    'darkGreen': 0xFF008000,
    'darkMagenta': 0xFF800080,
    'darkRed': 0xFF800000,
    'darkYellow': 0xFF808000,
    'darkGray': 0xFF808080,
    'lightGray': 0xFFC0C0C0,
  };
  final color = colors[value];
  return color == null ? null : Color(color);
}
