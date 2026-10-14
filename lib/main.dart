import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import 'src/app.dart';

export 'src/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize(dismissPdfiumWasmWarnings: true);
  runApp(const MainApp());
}
