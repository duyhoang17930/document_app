import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/office_app_colors.dart';
import 'app_icon.dart';
import 'app_iconify.dart';

class AppSearchField extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final height = compact ? 36.0 : 46.0;
    final horizontalPadding = compact ? 10.0 : 12.0;
    final radius = compact ? 14.0 : 18.0;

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
              controller: controller,
              focusNode: focusNode,
              readOnly: readOnly,
              autofocus: autofocus,
              onChanged: onChanged,
              onTap: onTap,
              textInputAction: textInputAction,
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(
                fontFamily: AppTypography.textFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                fontSize: fontSize,
                color: scheme.onSurface,
              ),
              decoration: InputDecoration(
                hintText: hintText,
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
              ),
            ),
          ),
        ],
      ),
    );
  }
}
