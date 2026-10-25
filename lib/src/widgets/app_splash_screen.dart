import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:document_app/design_system/design_system.dart';

class AppSplashScreen extends StatefulWidget {
  const AppSplashScreen({
    required this.isVietnamese,
    required this.onFinished,
    super.key,
  });

  final bool isVietnamese;
  final VoidCallback onFinished;

  @override
  State<AppSplashScreen> createState() => _AppSplashScreenState();
}

class _AppSplashScreenState extends State<AppSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _markAnimation;
  late final Animation<double> _titleAnimation;
  late final Animation<double> _taglineAnimation;
  bool _started = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 700),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed) _finish();
        });
    _markAnimation = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0, .62, curve: AppMotion.curve),
    );
    _titleAnimation = CurvedAnimation(
      parent: _controller,
      curve: const Interval(.22, .82, curve: Curves.easeOutCubic),
    );
    _taglineAnimation = CurvedAnimation(
      parent: _controller,
      curve: const Interval(.38, 1, curve: Curves.easeOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final duration = AppMotion.resolve(
      context,
      const Duration(milliseconds: 700),
    );
    _controller.duration = duration;
    if (duration == Duration.zero) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _controller.value = 1;
        _finish();
      });
    } else {
      _controller.forward();
    }
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    widget.onFinished();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _animated({
    required Animation<double> animation,
    required Widget child,
    double distance = 16,
    double startScale = 1,
  }) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final progress = animation.value.clamp(0.0, 1.0).toDouble();
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, distance * (1 - progress)),
            child: Transform.scale(
              scale: startScale + ((1 - startScale) * progress),
              child: child,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tagline = widget.isVietnamese
        ? 'Lựa chọn thông minh cho hiệu suất làm việc văn phòng'
        : 'A smart choice for office productivity';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: Transform.translate(
              offset: const Offset(0, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _animated(
                    animation: _markAnimation,
                    startScale: .78,
                    distance: 20,
                    child: const _SplashMark(),
                  ),
                  const SizedBox(height: 38),
                  _animated(
                    animation: _titleAnimation,
                    distance: 12,
                    child: RichText(
                      text: TextSpan(
                        style: AppTypography.displayLarge.copyWith(
                          fontSize: 34,
                          letterSpacing: -.8,
                        ),
                        children: [
                          TextSpan(
                            text: 'Word ',
                            style: TextStyle(color: AppTheme.blue),
                          ),
                          TextSpan(
                            text: 'Office',
                            style: TextStyle(color: Colors.black),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _animated(
                    animation: _taglineAnimation,
                    distance: 10,
                    child: SizedBox(
                      width: 330,
                      child: Text(
                        tagline,
                        textAlign: TextAlign.center,
                        style: AppTypography.textRegular.copyWith(
                          color: Colors.black,
                          fontSize: 17,
                          height: 1.28,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SplashMark extends StatelessWidget {
  const _SplashMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 132,
      height: 132,
      decoration: BoxDecoration(
        color: const Color(0xFF1800B8),
        borderRadius: BorderRadius.circular(31),
      ),
      child: const CustomPaint(painter: _SplashDocumentPainter()),
    );
  }
}




class _SplashDocumentPainter extends CustomPainter {
  const _SplashDocumentPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 132;
    canvas.save();
    canvas.scale(scale);

    final purple = Paint()..color = const Color(0xFF1800C9);
    final paper = Paint()..color = Colors.white;
    final blue = Paint()..color = const Color(0xFF1260E8);

    // Nền tím
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(12, 8, 108, 116),
        const Radius.circular(25),
      ),
      purple,
    );

    // Tờ giấy lớn hơn
    final document = RRect.fromRectAndRadius(
      const Rect.fromLTWH(29, 16, 74, 96),
      const Radius.circular(11),
    );
    canvas.drawRRect(document, paper);

    // Góc gấp
    final fold = Path()
      ..moveTo(83, 16)
      ..lineTo(103, 36)
      ..lineTo(83, 36)
      ..close();
    canvas.drawPath(fold, blue);

    // Chữ W lớn hơn
    final wPainter = TextPainter(
      text: const TextSpan(
        text: 'W',
        style: TextStyle(
          color: Color(0xFF1260E8),
          fontFamily: AppTypography.displayFamily,
          fontSize: 28,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    wPainter.paint(canvas, const Offset(34, 28));

    // Các đường ngang
    blue
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.2;

    for (final line in const [
      (58.0, 49.0, 89.0),
      (38.0, 59.0, 89.0),
      (38.0, 69.0, 89.0),
      (38.0, 79.0, 56.0),
    ]) {
      canvas.drawLine(
        Offset(line.$1, line.$2),
        Offset(line.$3, line.$2),
        blue,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}


