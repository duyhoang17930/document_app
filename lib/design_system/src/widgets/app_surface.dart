import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/app_gradients.dart';
import '../theme/office_app_colors.dart';

class AppSurface extends StatelessWidget {
  const AppSurface({required this.child, this.padding, this.margin, super.key});

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final colors = OfficeAppColors.of(context);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: AppRadius.card,
        border: Border.all(color: colors.divider),
        boxShadow: [
          BoxShadow(color: colors.shadow, blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: AppRadius.card,
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding ?? const EdgeInsets.all(AppSpacing.md),
          child: child,
        ),
      ),
    );
  }
}

class AppGradientBackground extends StatelessWidget {
  const AppGradientBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(gradient: AppGradients.background(context)),
      child: child,
    );
  }
}

class AppLowerPerimeterBorder extends StatelessWidget {
  const AppLowerPerimeterBorder({
    required this.child,
    required this.color,
    required this.radius,
    this.startFraction = .5,
    this.strokeWidth = 1,
    super.key,
  });

  final Widget child;
  final Color color;
  final double radius;
  final double startFraction;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _AppLowerPerimeterPainter(
      color: color,
      radius: radius,
      startFraction: startFraction,
      strokeWidth: strokeWidth,
    ),
    child: child,
  );
}

class _AppLowerPerimeterPainter extends CustomPainter {
  const _AppLowerPerimeterPainter({
    required this.color,
    required this.radius,
    required this.startFraction,
    required this.strokeWidth,
  });

  final Color color;
  final double radius;
  final double startFraction;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = strokeWidth / 2;
    final corner = radius.clamp(0, size.shortestSide / 2).toDouble();
    final start = size.height * startFraction.clamp(0, 1);
    final path = Path()
      ..moveTo(inset, start)
      ..lineTo(inset, size.height - corner)
      ..quadraticBezierTo(
        inset,
        size.height - inset,
        corner,
        size.height - inset,
      )
      ..lineTo(size.width - corner, size.height - inset)
      ..quadraticBezierTo(
        size.width - inset,
        size.height - inset,
        size.width - inset,
        size.height - corner,
      )
      ..lineTo(size.width - inset, start);
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0), color],
        ).createShader(Rect.fromLTWH(0, start, size.width, size.height - start))
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
  }

  @override
  bool shouldRepaint(covariant _AppLowerPerimeterPainter oldDelegate) =>
      color != oldDelegate.color ||
      radius != oldDelegate.radius ||
      startFraction != oldDelegate.startFraction ||
      strokeWidth != oldDelegate.strokeWidth;
}

class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({required this.title, this.action, super.key});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (action != null) action!,
      ],
    );
  }
}
