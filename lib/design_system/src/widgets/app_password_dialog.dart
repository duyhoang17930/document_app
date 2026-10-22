import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_iconify.dart';

/// The compact password card used by the app's PDF flows.
class AppPasswordDialog extends StatefulWidget {
  const AppPasswordDialog({
    required this.title,
    required this.cancelLabel,
    required this.submitLabel,
    required this.onCancel,
    required this.onSubmit,
    this.hintText = 'Nhập mật khẩu',
    this.errorText,
    this.allowEmpty = false,
    super.key,
  });

  final String title;
  final String hintText;
  final String cancelLabel;
  final String submitLabel;
  final String? errorText;
  final bool allowEmpty;
  final VoidCallback onCancel;
  final ValueChanged<String> onSubmit;

  @override
  State<AppPasswordDialog> createState() => _AppPasswordDialogState();
}

class _AppPasswordDialogState extends State<AppPasswordDialog> {
  final _controller = TextEditingController();
  var _obscure = true;

  bool get _canSubmit =>
      widget.allowEmpty || _controller.text.trim().isNotEmpty;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final titleStyle = AppTypography.textSemibold.copyWith(
      fontSize: 20,
      height: 1.2,
      color: scheme.onSurface,
    );
    final controlStyle = AppTypography.textSemibold.copyWith(
      fontSize: 18,
      height: 1.2,
      color: scheme.onSurface,
    );
    final buttonStyle = AppTypography.textSemibold.copyWith(
      fontSize: 16,
      height: 1.2,
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.card),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.title, textAlign: TextAlign.center, style: titleStyle),
            const SizedBox(height: 20),
            TextField(
              controller: _controller,
              autofocus: true,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              enableSuggestions: false,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              onSubmitted: _canSubmit ? widget.onSubmit : null,
              style: controlStyle,
              decoration: InputDecoration(
                hintText: widget.hintText,
                hintStyle: controlStyle.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: .42),
                ),
                errorText: widget.errorText,
                filled: true,
                fillColor: scheme.surface,
                border: OutlineInputBorder(
                  borderRadius: AppRadius.button,
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: AppRadius.button,
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: AppRadius.button,
                  borderSide: BorderSide(color: scheme.primary, width: 1),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: AppIconifyMaterial(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 22,
                    color: scheme.onSurfaceVariant.withValues(alpha: .5),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: FilledButton(
                      onPressed: widget.onCancel,
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.surfaceContainerHighest,
                        foregroundColor: scheme.onSurfaceVariant,
                        padding: EdgeInsets.zero,
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppRadius.button,
                        ),
                      ),
                      child: Text(widget.cancelLabel, style: buttonStyle),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: FilledButton(
                      onPressed: _canSubmit
                          ? () => widget.onSubmit(_controller.text)
                          : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.primary,
                        disabledBackgroundColor: scheme.primary.withValues(
                          alpha: .45,
                        ),
                        foregroundColor: Colors.white,
                        disabledForegroundColor: Colors.white,
                        padding: EdgeInsets.zero,
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppRadius.button,
                        ),
                      ),
                      child: Text(widget.submitLabel, style: buttonStyle),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
