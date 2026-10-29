import 'package:flutter/material.dart';

import 'package:document_app/design_system/design_system.dart';

class ToolSuccessAction {
  const ToolSuccessAction({
    required this.label,
    required this.action,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final String action;
  final VoidCallback onTap;
  final bool enabled;
}

/// The common success layout used after a tool produces an output file.
///
/// Tool-specific screens only provide the primary action and the actions that
/// make sense for their output. The visual hierarchy stays the same across
/// conversions, scans, exports, and generated office files.
class ToolSuccessLayout extends StatelessWidget {
  const ToolSuccessLayout({
    required this.successTitle,
    required this.fileName,
    required this.preview,
    required this.primaryLabel,
    required this.primaryAction,
    required this.sectionTitle,
    required this.actions,
    required this.onClose,
    this.primaryBusy = false,
    this.outputPicker,
    this.notice,
    this.details,
    super.key,
  });

  final String successTitle;
  final String fileName;
  final Widget preview;
  final String primaryLabel;
  final VoidCallback? primaryAction;
  final String sectionTitle;
  final List<ToolSuccessAction> actions;
  final VoidCallback onClose;
  final bool primaryBusy;
  final Widget? outputPicker;
  final Widget? notice;
  final Widget? details;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pageBackground = scheme.brightness == Brightness.light
        ? Colors.white
        : scheme.surface;

    return Scaffold(
      backgroundColor: pageBackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            4,
            AppSpacing.md,
            AppSpacing.xl,
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: onClose,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                key: const ValueKey('tool-success-close'),
                icon: AppIconifyMaterial(
                  Icons.close,
                  size: 20,
                  color: scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 28),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const _ToolSuccessMark(),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    successTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.textFamily,
                      fontFamilyFallback: AppTypography.fallbackFamilies,
                      color: scheme.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      height: 1.1,
                    ),
                  ),
                ),
              ],
            ),
            if (notice != null) ...[
              const SizedBox(height: AppSpacing.sm),
              notice!,
            ],
            const SizedBox(height: 24),
            Center(child: preview),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Text(
                fileName,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.textFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: scheme.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  height: 1.18,
                ),
              ),
            ),
            if (outputPicker != null) ...[
              const SizedBox(height: AppSpacing.sm),
              outputPicker!,
            ],
            const SizedBox(height: 18),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: primaryBusy ? null : primaryAction,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF2588F8),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: scheme.surfaceContainerHighest,
                  disabledForegroundColor: scheme.onSurfaceVariant,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: AppTypography.textFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: primaryBusy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(primaryLabel),
              ),
            ),
            const SizedBox(height: 16),
            Divider(color: scheme.outlineVariant.withValues(alpha: .65)),
            const SizedBox(height: 14),
            Text(
              sectionTitle,
              style: TextStyle(
                fontFamily: AppTypography.textFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                color: scheme.onSurface,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 12),
            ToolSuccessActionGrid(actions: actions),
            if (details != null) ...[const SizedBox(height: 20), details!],
          ],
        ),
      ),
    );
  }
}

class ToolSuccessPreview extends StatelessWidget {
  const ToolSuccessPreview({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: 58,
    height: 74,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(6),
      boxShadow: [
        BoxShadow(
          color: Theme.of(context).colorScheme.shadow.withValues(alpha: .08),
          blurRadius: 3,
          offset: const Offset(0, 1),
        ),
      ],
    ),
    child: child,
  );
}

class ToolSuccessActionGrid extends StatelessWidget {
  const ToolSuccessActionGrid({required this.actions, super.key});

  final List<ToolSuccessAction> actions;

  @override
  Widget build(BuildContext context) => GridView.builder(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    itemCount: actions.length,
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 3,
      crossAxisSpacing: 8,
      mainAxisSpacing: 8,
      childAspectRatio: 1.35,
    ),
    itemBuilder: (context, index) {
      final action = actions[index];
      return _ToolSuccessActionCard(action: action);
    },
  );
}

class _ToolSuccessMark extends StatelessWidget {
  const _ToolSuccessMark();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(color: Color(0xFF16B364), shape: BoxShape.circle),
    child: SizedBox(
      width: 16,
      height: 16,
      child: AppIconifyMaterial(Icons.check, size: 11, color: Colors.white),
    ),
  );
}

class _ToolSuccessActionCard extends StatelessWidget {
  const _ToolSuccessActionCard({required this.action});

  final ToolSuccessAction action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(12);
    return Material(
      color: scheme.brightness == Brightness.light
          ? const Color(0xFFF8F8FC)
          : scheme.surfaceContainerHighest,
      borderRadius: radius,
      child: InkWell(
        onTap: action.enabled ? action.onTap : null,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.brightness == Brightness.light
                      ? const Color(0xFFF0F0F4)
                      : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SizedBox(
                  width: 42,
                  height: 36,
                  child: _ToolSuccessActionIcon(action: action.action),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                action.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.textFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: action.enabled
                      ? scheme.onSurface
                      : scheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolSuccessActionIcon extends StatelessWidget {
  const _ToolSuccessActionIcon({required this.action});

  final String action;

  @override
  Widget build(BuildContext context) {
    if (action == 'home') {
      return const Icon(Icons.home, size: 32, color: Color(0xFF2588F8));
    }
    final asset = switch (action) {
      'annotate' => 'assets/icons/word_office_transparent/annotate.png',
      'sign' => 'assets/icons/word_office_transparent/sign.png',
      'print' => 'assets/icons/word_office_transparent/print.png',
      'share' => 'assets/icons/word_office_transparent/share.png',
      _ => null,
    };
    final icon = switch (action) {
      'annotate' => Icons.edit_note,
      'sign' => Icons.draw,
      'print' => Icons.print_outlined,
      'share' => Icons.ios_share_outlined,
      'open' => Icons.open_in_new,
      'save' => Icons.save_outlined,
      'export' => Icons.save_alt_outlined,
      'preview' => Icons.visibility_outlined,
      _ => Icons.build_outlined,
    };
    final color = switch (action) {
      'annotate' => const Color(0xFFEF4652),
      'sign' => const Color(0xFF7C3AED),
      'print' => const Color(0xFF2588F8),
      'share' => const Color(0xFF16B364),
      'open' => const Color(0xFF2588F8),
      'save' => const Color(0xFF2588F8),
      'export' => const Color(0xFFF59E0B),
      'preview' => const Color(0xFF7C3AED),
      _ => Theme.of(context).colorScheme.primary,
    };
    if (asset == null) {
      return AppIconifyMaterial(icon, size: 29, color: color);
    }
    return Image.asset(
      asset,
      width: 32,
      height: 32,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) =>
          AppIconifyMaterial(icon, size: 29, color: color),
    );
  }
}
