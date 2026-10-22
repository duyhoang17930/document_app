import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/office_app_colors.dart';
import 'app_icon.dart';
import 'app_iconify.dart';

class AppSearchField extends StatefulWidget {
  const AppSearchField({
    required this.hintText,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onTap,
    this.readOnly = false,
    this.autofocus = false,
    this.textInputAction,
    this.compact = false,
    this.fontSize = 15,
    super.key,
  });

  final String hintText;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final bool readOnly;
  final bool autofocus;
  final TextInputAction? textInputAction;
  final bool compact;
  final double fontSize;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  late final TextEditingController _localController;
  bool _hasText = false;

  TextEditingController get _effectiveController =>
      widget.controller ?? _localController;

  @override
  void initState() {
    super.initState();
    _localController = TextEditingController();
    _hasText = _effectiveController.text.isNotEmpty;
    _effectiveController.addListener(_handleControllerChanged);
  }

  @override
  void didUpdateWidget(covariant AppSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      final oldController = oldWidget.controller ?? _localController;
      oldController.removeListener(_handleControllerChanged);
      _hasText = _effectiveController.text.isNotEmpty;
      _effectiveController.addListener(_handleControllerChanged);
    }
  }

  @override
  void dispose() {
    _effectiveController.removeListener(_handleControllerChanged);
    _localController.dispose();
    super.dispose();
  }

  void _handleControllerChanged() {
    final hasText = _effectiveController.text.isNotEmpty;
    if (hasText != _hasText && mounted) {
      setState(() => _hasText = hasText);
    }
  }

  void _clearText() {
    _effectiveController.clear();
    widget.onChanged?.call('');
    if (!widget.readOnly) {
      widget.focusNode?.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final height = widget.compact ? 36.0 : 46.0;
    final horizontalPadding = widget.compact ? 10.0 : 12.0;
    final radius = widget.compact ? 14.0 : 18.0;

    return Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: OfficeAppColors.of(context).accentBorder),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [
          BoxShadow(
            color: Color(0x183A9AEB),
            blurRadius: 8,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          AppIconifyMaterial(
            AppIcons.search,
            assetPath: 'assets/icons/home/search.svg',
            size: 18,
            assetColor: scheme.onSurfaceVariant,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _effectiveController,
              focusNode: widget.focusNode,
              readOnly: widget.readOnly,
              autofocus: widget.autofocus,
              onChanged: widget.onChanged,
              onTap: widget.onTap,
              textInputAction: widget.textInputAction,
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(
                fontFamily: AppTypography.textFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                fontSize: widget.fontSize,
                color: scheme.onSurface,
              ),
              decoration: InputDecoration(
                hintText: widget.hintText,
                hintStyle: TextStyle(color: scheme.onSurfaceVariant),
                filled: false,
                fillColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                suffixIcon: _hasText && !widget.readOnly
                    ? IconButton(
                        onPressed: _clearText,
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).deleteButtonTooltip,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        icon: AppIconifyMaterial(
                          Icons.close_rounded,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                      )
                    : null,
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 28,
                  minHeight: 28,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
