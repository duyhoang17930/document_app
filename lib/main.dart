import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import 'src/app.dart';

export 'src/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  runApp(const MainApp());
}
