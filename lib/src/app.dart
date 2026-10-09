import 'package:flutter/material.dart';

import 'package:document_app_core/document_app_core.dart';

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DocumentApp',
      home: Scaffold(
        appBar: AppBar(title: const Text('DocumentApp')),
        body: Center(
          child: Text('Core foundation ready · ${DocumentFileType.pdf.name}'),
        ),
      ),
    );
  }
}
