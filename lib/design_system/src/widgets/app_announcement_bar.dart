import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/office_app_colors.dart';

enum AppAnnouncementKind { info, success, warning, error }

/// Displays short app-wide feedback in the same card style as Home.
abstract final class AppAnnouncementBar {
  static OverlayEntry? _entry;
  static Timer? _dismissTimer;
  static int _announcementId = 0;

  static void show(
    BuildContext context, {
    required String message,
    AppAnnouncementKind kind = AppAnnouncementKind.info,
    Duration duration = const Duration(seconds: 4),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final overlay = Overlay.of(context, rootOverlay: true);
    final safeTop = MediaQuery.paddingOf(context).top;
    final appBarHeight =
        context
            .findAncestorWidgetOfExactType<Scaffold>()
            ?.appBar
            ?.preferredSize
            .height ??
        0.0;
    final top = safeTop + appBarHeight + 8;

    _dismissTimer?.cancel();
    _entry?.remove();
    _entry?.dispose();
    final announcementId = ++_announcementId;
    final entry = OverlayEntry(
      builder: (_) => PositionedDirectional(
        top: top,
        start: 14,
        end: 14,
        child: _AnnouncementCard(
          message: message,
          kind: kind,
          actionLabel: actionLabel,
          onAction: onAction,
          onDismiss: () => _dismiss(announcementId),
        ),
      ),
    );
    _entry = entry;
    overlay.insert(entry);
    _dismissTimer = Timer(duration, () {
      _dismiss(announcementId);
    });
  }

  static void _dismiss(int announcementId) {
    if (_announcementId != announcementId) return;
    _dismissTimer?.cancel();
    _dismissTimer = null;
    final entry = _entry;
    _entry = null;
    entry?.remove();
    entry?.dispose();
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({
    required this.message,
    required this.kind,
    required this.onDismiss,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final AppAnnouncementKind kind;
  final VoidCallback onDismiss;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final appColors = OfficeAppColors.of(context);
    final (icon, accent) = switch (kind) {
      AppAnnouncementKind.info => (Icons.info_outline_rounded, scheme.primary),
      AppAnnouncementKind.success => (
        Icons.check_circle_outline_rounded,
        const Color(0xFF168A5B),
      ),
      AppAnnouncementKind.warning => (
        Icons.warning_amber_rounded,
        const Color(0xFFB76A00),
      ),
      AppAnnouncementKind.error => (Icons.error_outline_rounded, scheme.error),
    };

    return Semantics(
      liveRegion: true,
      child: Material(
        color: scheme.surface,
        elevation: 8,
        shadowColor: appColors.shadow,
        borderRadius: AppRadius.menu,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: AppRadius.menu,
            border: Border.all(color: appColors.accentBorder),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .12),
                  borderRadius: AppRadius.button,
                ),
                child: Icon(icon, color: accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontFamily: AppTypography.textFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    height: 1.3,
                  ),
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () {
                    onDismiss();
                    onAction?.call();
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.primary,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
