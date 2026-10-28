import 'package:flutter/material.dart';
import 'package:document_app/core/document_app_core.dart';

/// Folded-page artwork matching the Office and PDF placeholders.
class FileTypeArtwork extends StatelessWidget {
  const FileTypeArtwork({required this.type, super.key});
  final DocumentFileType type;
  @override
  Widget build(BuildContext context) {
    final color = switch (type) {
      DocumentFileType.image => const Color(0xff7c3aed),
      DocumentFileType.zip => const Color(0xffd18a15),
      _ => const Color(0xff7b8492),
    };
    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: 52,
        height: 70,
        child: CustomPaint(
          painter: _PagePainter(color),
          child: Align(
            alignment: const Alignment(-.35, -.2),
            child: Icon(
              switch (type) {
                DocumentFileType.image => Icons.image_outlined,
                DocumentFileType.zip => Icons.folder_zip_outlined,
                _ => Icons.insert_drive_file_outlined,
              },
              size: 25,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

class _PagePainter extends CustomPainter {
  const _PagePainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()
      ..moveTo(6, 1)
      ..lineTo(36, 1)
      ..lineTo(51, 16)
      ..lineTo(51, 63)
      ..quadraticBezierTo(51, 69, 45, 69)
      ..lineTo(7, 69)
      ..quadraticBezierTo(1, 69, 1, 63)
      ..lineTo(1, 7)
      ..quadraticBezierTo(1, 1, 6, 1)
      ..close();
    canvas.drawPath(outline, Paint()..color = Colors.white);
    final edge = Paint()
      ..color = const Color(0xffdcdedf)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9;
    canvas.drawPath(outline, edge);
    final fold = Path()
      ..moveTo(36, 1)
      ..lineTo(36, 11)
      ..quadraticBezierTo(36, 16, 41, 16)
      ..lineTo(51, 16)
      ..close();
    canvas.drawPath(fold, Paint()..color = const Color(0xfffafafa));
    canvas.drawPath(fold, edge);
    final line = Paint()
      ..color = color.withValues(alpha: .25)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(9, 45), const Offset(42, 45), line);
    canvas.drawLine(const Offset(9, 51), const Offset(42, 51), line);
    canvas.drawLine(const Offset(9, 57), const Offset(29, 57), line);
  }

  @override
  bool shouldRepaint(_PagePainter oldDelegate) => oldDelegate.color != color;
}
