import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'word_pdf_cancel.dart';

/// Optional desktop renderer. Each call owns a disposable, macro-disabled
/// LibreOffice profile. No original file, user profile, or running instance is used.
Future<Uint8List> renderWordPdfDesktop(
  Uint8List snapshot,
  WordPdfCancellation cancel,
) async {
  final root = await Directory.systemTemp.createTemp('document-app-word-pdf-');
  Process? process;
  void Function()? unlisten;
  try {
    cancel.check();
    await File(
      '${root.path}/snapshot.docx',
    ).writeAsBytes(snapshot, flush: true);
    final profile = Directory('${root.path}/profile');
    await profile.create();
    await File('${profile.path}/registrymodifications.xcu').writeAsString('''
<?xml version="1.0" encoding="UTF-8"?>
<oor:items xmlns:oor="http://openoffice.org/2001/registry">
<item oor:path="/org.openoffice.Office.Common/Security/Scripting"><prop oor:name="MacroSecurityLevel" oor:op="fuse"><value>3</value></prop></item>
</oor:items>''');
    final executable =
        Platform.isLinux &&
            await File('/usr/lib/libreoffice/program/soffice.bin').exists()
        ? '/usr/lib/libreoffice/program/soffice.bin'
        : Platform.isMacOS
        ? '/Applications/LibreOffice.app/Contents/MacOS/soffice'
        : Platform.isWindows
        ? 'soffice.exe'
        : 'libreoffice';
    var code = 81;
    for (var attempt = 0; attempt < 2 && code == 81; attempt++) {
      cancel.check();
      process = await Process.start(
        executable,
        [
          '-env:UserInstallation=${profile.uri}',
          '--headless',
          '--nologo',
          '--nodefault',
          '--nofirststartwizard',
          '--convert-to',
          'pdf:writer_pdf_Export:{"ExportNotes":{"type":"boolean","value":"false"}}',
          '--outdir',
          root.path,
          '${root.path}/snapshot.docx',
        ],
        environment: {
          'GSETTINGS_BACKEND': 'memory',
          'SAL_USE_VCLPLUGIN': 'svp',
        },
      );
      unlisten = cancel.listen(() => process?.kill());
      // Drain without logging: converter messages are not document diagnostics.
      final streams = Future.wait([
        process.stdout.drain<void>(),
        process.stderr.drain<void>(),
      ]).then<void>((_) {}, onError: (Object _, StackTrace __) {});
      code = await process.exitCode.timeout(const Duration(minutes: 2));
      await streams;
      unlisten();
      unlisten = null;
      // A newly initialized LibreOffice profile requests one restart (code 81).
    }
    cancel.check();
    final output = File('${root.path}/snapshot.pdf');
    if (code != 0 || !await output.exists()) {
      throw const FormatException('pdfDesktopRenderFailed');
    }
    return await output.readAsBytes();
  } on ProcessException {
    throw UnsupportedError('pdfDesktopRendererUnavailable');
  } finally {
    unlisten?.call();
    process?.kill();
    if (process != null) {
      try {
        await process.exitCode.timeout(const Duration(seconds: 3));
      } catch (_) {
        try {
          process.kill(ProcessSignal.sigkill);
        } catch (_) {}
      }
    }
    try {
      await root.delete(recursive: true);
    } on FileSystemException {
      // Retain an inaccessible temporary directory; do not mask the outcome.
    }
  }
}
