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
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final AnimationController _loadingController;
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
    _loadingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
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
      _loadingController.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _controller.value = 1;
        _finish();
      });
    } else {
      _controller.forward();
      _loadingController.repeat(reverse: true);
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
    _loadingController.dispose();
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
          child: LayoutBuilder(
            builder: (context, constraints) {
              final taglineWidth = constraints.maxWidth < 330
                  ? constraints.maxWidth
                  : 330.0;
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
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
                            child: _SplashMark(animation: _loadingController),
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
                              width: taglineWidth,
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
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SplashMark extends StatelessWidget {
  const _SplashMark({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 132,
      height: 132,
      decoration: BoxDecoration(
        color: const Color(0xFF1800B8),
        borderRadius: BorderRadius.circular(31),
      ),
      child: CustomPaint(painter: _SplashDocumentPainter(animation)),
    );
  }
}

class _SplashDocumentPainter extends CustomPainter {
  _SplashDocumentPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 132;
    canvas.save();
    canvas.scale(scale);

    final paper = Paint()..color = Colors.white;
    final blue = Paint()..color = const Color(0xFF1260E8);

    // Tờ giấy lớn hơn
    final document = RRect.fromRectAndRadius(
      const Rect.fromLTWH(28, 12, 76, 100),
      const Radius.circular(13),
    );
    canvas.drawRRect(document, paper);

    // Góc gấp
    final fold = Path()
      ..moveTo(84, 12)
      ..lineTo(104, 32)
      ..lineTo(84, 32)
      ..close();
    canvas.drawPath(fold, blue);

    // Chữ W lớn hơn
    final wPainter = TextPainter(
      text: const TextSpan(
        text: 'W',
        style: TextStyle(
          color: Color(0xFF1260E8),
          fontFamily: AppTypography.displayFamily,
          fontSize: 34,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    wPainter.paint(canvas, const Offset(38, 27));

    // Các đường ngang
    blue
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4.5;

    const lines = [
      (71.0, 58.0, 89.0),
      (43.0, 70.0, 91.0),
      (43.0, 82.0, 91.0),
      (43.0, 94.0, 68.0),
    ];
    final progress = animation.value;
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      final start = index * .19;
      final lineProgress = ((progress - start) / .29)
          .clamp(0.0, 1.0)
          .toDouble();
      if (lineProgress == 0) continue;
      canvas.drawLine(
        Offset(line.$1, line.$2),
        Offset(line.$1 + ((line.$3 - line.$1) * lineProgress), line.$2),
        blue,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
