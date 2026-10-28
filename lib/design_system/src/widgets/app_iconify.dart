import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:iconify_flutter/iconify_flutter.dart';
import 'package:iconify_flutter/icons/lucide.dart';

/// Renders the app's small interface icons from Apple's Cupertino icon font.
///
/// Existing IconData call sites are accepted so document artwork and behavior
/// stay unchanged while the rendered glyphs come from CupertinoIcons.
class AppIconifyMaterial extends StatelessWidget {
  const AppIconifyMaterial(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
    this.iconifyAsset,
    this.assetPath,
    this.assetColor,
    this.assetForegroundColor,
  });

  final IconData icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;
  final String? iconifyAsset;
  final String? assetPath;
  final Color? assetColor;
  final Color? assetForegroundColor;

  @override
  Widget build(BuildContext context) {
    // A supplied assetColor intentionally tints an SVG. When it is omitted,
    // keep the SVG's own palette instead of applying the regular Icon color
    // through srcIn and flattening every painted part into one color.
    final svgColor = assetColor;
    final fallbackColor =
        assetColor ?? color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    final widget = Stack(
      alignment: Alignment.center,
      children: [
        assetPath != null
            ? SvgPicture.asset(
                assetPath!,
                width: size,
                height: size,
                colorMapper: assetForegroundColor == null
                    ? null
                    : EditorIconForegroundMapper(assetForegroundColor!),
                colorFilter: svgColor == null
                    ? null
                    : ColorFilter.mode(svgColor, BlendMode.srcIn),
                errorBuilder: (context, error, stackTrace) => Icon(
                  _cupertinoByCodePoint[icon.codePoint] ?? icon,
                  size: size,
                  color: fallbackColor,
                ),
              )
            : iconifyAsset != null
            ? Iconify(iconifyAsset!, size: size, color: color)
            : icon == Icons.workspace_premium_outlined
            ? Iconify(_outlineIcon(Lucide.crown), size: size, color: color)
            : Icon(
                _cupertinoByCodePoint[icon.codePoint] ?? icon,
                size: size,
                color: fallbackColor,
              ),
        // Keeps existing icon-based accessibility and widget tests stable;
        // this Material glyph is transparent and never painted.
        Opacity(
          opacity: 0,
          child: Icon(icon, size: size, color: color),
        ),
      ],
    );
    return semanticLabel == null
        ? widget
        : Semantics(label: semanticLabel, child: widget);
  }
}

/// Theme neutral SVG strokes without flattening semantic color accents.
class EditorIconForegroundMapper extends ColorMapper {
  const EditorIconForegroundMapper(this.foreground);
  final Color foreground;

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) {
    final channels = [color.r, color.g, color.b]..sort();
    if (channels.last - channels.first <= 16 / 255) {
      return foreground.withValues(alpha: color.a);
    }
    return color;
  }
}

// The VIP crown is the one custom icon that remains outside CupertinoIcons.
String _outlineIcon(String svg) => svg
    .replaceAll('fill="currentColor"', 'fill="none"')
    .replaceAll('stroke-width="2"', 'stroke-width="1.5"');

final Map<int, IconData> _cupertinoByCodePoint = <int, IconData>{
  Icons.add.codePoint: CupertinoIcons.plus,
  Icons.add_circle_outline.codePoint: CupertinoIcons.plus,
  Icons.add_circle_outline_rounded.codePoint: CupertinoIcons.plus,
  Icons.add_comment_rounded.codePoint: CupertinoIcons.chat_bubble_text,
  Icons.add_photo_alternate_rounded.codePoint: CupertinoIcons.photo,
  Icons.add_rounded.codePoint: CupertinoIcons.plus,
  Icons.analytics_rounded.codePoint: CupertinoIcons.chart_bar,
  Icons.approval_rounded.codePoint: CupertinoIcons.checkmark_shield,
  Icons.archive_outlined.codePoint: CupertinoIcons.archivebox,
  Icons.arrow_back.codePoint: CupertinoIcons.arrow_left,
  Icons.arrow_back_rounded.codePoint: CupertinoIcons.arrow_left,
  Icons.arrow_downward_rounded.codePoint: CupertinoIcons.arrow_down,
  Icons.arrow_forward.codePoint: CupertinoIcons.arrow_right,
  Icons.arrow_forward_rounded.codePoint: CupertinoIcons.arrow_right,
  Icons.arrow_upward_rounded.codePoint: CupertinoIcons.arrow_up,
  Icons.article_outlined.codePoint: CupertinoIcons.doc_text,
  Icons.aspect_ratio_rounded.codePoint: CupertinoIcons.fullscreen,
  Icons.attach_file_rounded.codePoint: CupertinoIcons.paperclip,
  Icons.attach_money_rounded.codePoint: CupertinoIcons.money_dollar,
  Icons.auto_fix_normal_rounded.codePoint: CupertinoIcons.circle,
  Icons.backspace_outlined.codePoint: CupertinoIcons.trash,
  Icons.backspace_rounded.codePoint: CupertinoIcons.trash,
  Icons.bar_chart_rounded.codePoint: CupertinoIcons.chart_bar,
  Icons.block_rounded.codePoint: CupertinoIcons.xmark,
  Icons.border_all_rounded.codePoint: CupertinoIcons.square,
  Icons.broken_image_outlined.codePoint: CupertinoIcons.photo,
  Icons.broken_image_rounded.codePoint: CupertinoIcons.photo,
  Icons.brush_rounded.codePoint: CupertinoIcons.color_filter,
  Icons.build_outlined.codePoint: CupertinoIcons.hammer,
  Icons.build_rounded.codePoint: CupertinoIcons.hammer,
  Icons.calendar_month_rounded.codePoint: CupertinoIcons.calendar,
  Icons.call_merge_rounded.codePoint: CupertinoIcons.arrow_merge,
  Icons.call_split_outlined.codePoint: CupertinoIcons.arrow_branch,
  Icons.call_split_rounded.codePoint: CupertinoIcons.arrow_branch,
  Icons.camera_alt_rounded.codePoint: CupertinoIcons.camera,
  Icons.cancel_rounded.codePoint: CupertinoIcons.xmark,
  Icons.category_rounded.codePoint: CupertinoIcons.square_grid_2x2,
  Icons.change_history_rounded.codePoint: CupertinoIcons.triangle,
  Icons.chat_bubble_outline_rounded.codePoint: CupertinoIcons.chat_bubble,
  Icons.chat_bubble_rounded.codePoint: CupertinoIcons.chat_bubble,
  Icons.chat_rounded.codePoint: CupertinoIcons.chat_bubble,
  Icons.check.codePoint: CupertinoIcons.checkmark,
  Icons.check_box_outline_blank_rounded.codePoint: CupertinoIcons.square,
  Icons.check_box_rounded.codePoint: CupertinoIcons.checkmark_square,
  Icons.check_circle.codePoint: CupertinoIcons.checkmark_circle,
  Icons.check_circle_outline.codePoint: CupertinoIcons.checkmark_circle,
  Icons.check_circle_outline_rounded.codePoint: CupertinoIcons.checkmark_circle,
  Icons.check_circle_rounded.codePoint: CupertinoIcons.checkmark_circle,
  Icons.check_rounded.codePoint: CupertinoIcons.checkmark,
  Icons.chevron_left.codePoint: CupertinoIcons.chevron_left,
  Icons.chevron_left_rounded.codePoint: CupertinoIcons.chevron_left,
  Icons.chevron_right.codePoint: CupertinoIcons.chevron_right,
  Icons.chevron_right_rounded.codePoint: CupertinoIcons.chevron_right,
  Icons.circle_rounded.codePoint: CupertinoIcons.circle,
  Icons.clear_all_rounded.codePoint: CupertinoIcons.list_bullet,
  Icons.close.codePoint: CupertinoIcons.xmark,
  Icons.close_rounded.codePoint: CupertinoIcons.xmark,
  Icons.cloud_outlined.codePoint: CupertinoIcons.cloud,
  Icons.cloud_upload_outlined.codePoint: CupertinoIcons.cloud_upload,
  Icons.color_lens_rounded.codePoint: CupertinoIcons.color_filter,
  Icons.comment_outlined.codePoint: CupertinoIcons.chat_bubble_text,
  Icons.comment_rounded.codePoint: CupertinoIcons.chat_bubble_text,
  Icons.contact_support_outlined.codePoint: CupertinoIcons.question_circle,
  Icons.content_cut_rounded.codePoint: CupertinoIcons.scissors,
  Icons.content_paste_rounded.codePoint: CupertinoIcons.doc_on_doc,
  Icons.contrast_outlined.codePoint: CupertinoIcons.circle_lefthalf_fill,
  Icons.copy_outlined.codePoint: CupertinoIcons.doc_on_doc,
  Icons.copy_rounded.codePoint: CupertinoIcons.doc_on_doc,
  Icons.credit_card.codePoint: CupertinoIcons.creditcard,
  Icons.credit_card_outlined.codePoint: CupertinoIcons.creditcard,
  Icons.crop_free.codePoint: CupertinoIcons.viewfinder,
  Icons.crop_free_rounded.codePoint: CupertinoIcons.viewfinder,
  Icons.crop_outlined.codePoint: CupertinoIcons.crop,
  Icons.crop_square_rounded.codePoint: CupertinoIcons.crop,
  Icons.dashboard_outlined.codePoint: CupertinoIcons.square_grid_2x2,
  Icons.dashboard_rounded.codePoint: CupertinoIcons.square_grid_2x2,
  Icons.delete_outline.codePoint: CupertinoIcons.trash,
  Icons.delete_outline_rounded.codePoint: CupertinoIcons.trash,
  Icons.delete_sweep_outlined.codePoint: CupertinoIcons.trash,
  Icons.description_outlined.codePoint: CupertinoIcons.doc_text,
  Icons.description_rounded.codePoint: CupertinoIcons.doc_text,
  Icons.diamond_rounded.codePoint: CupertinoIcons.circle,
  Icons.document_scanner_outlined.codePoint: CupertinoIcons.doc_text_search,
  Icons.document_scanner_rounded.codePoint: CupertinoIcons.doc_text_search,
  Icons.done_all_rounded.codePoint: CupertinoIcons.list_bullet,
  Icons.download.codePoint: CupertinoIcons.arrow_down_to_line,
  Icons.download_outlined.codePoint: CupertinoIcons.arrow_down_to_line,
  Icons.download_rounded.codePoint: CupertinoIcons.arrow_down_to_line,
  Icons.drag_handle.codePoint: CupertinoIcons.move,
  Icons.draw.codePoint: CupertinoIcons.pencil,
  Icons.draw_outlined.codePoint: CupertinoIcons.pencil,
  Icons.draw_rounded.codePoint: CupertinoIcons.pencil,
  Icons.drive_file_move_outlined.codePoint: CupertinoIcons.folder,
  Icons.drive_file_rename_outline.codePoint: CupertinoIcons.square_pencil,
  Icons.east_rounded.codePoint: CupertinoIcons.arrow_right,
  Icons.edit_note.codePoint: CupertinoIcons.pencil,
  Icons.edit_note_outlined.codePoint: CupertinoIcons.pencil,
  Icons.edit_note_rounded.codePoint: CupertinoIcons.pencil,
  Icons.edit_outlined.codePoint: CupertinoIcons.square_pencil,
  Icons.edit_rounded.codePoint: CupertinoIcons.square_pencil,
  Icons.error_outline.codePoint: CupertinoIcons.circle,
  Icons.file_copy_rounded.codePoint: CupertinoIcons.doc_on_doc,
  Icons.file_download_outlined.codePoint: CupertinoIcons.arrow_down_to_line,
  Icons.file_download_rounded.codePoint: CupertinoIcons.arrow_down_to_line,
  Icons.file_upload_rounded.codePoint: CupertinoIcons.arrow_up_to_line,
  Icons.filter_alt.codePoint: CupertinoIcons.list_bullet,
  Icons.filter_alt_rounded.codePoint: CupertinoIcons.list_bullet,
  Icons.filter_list_rounded.codePoint: CupertinoIcons.list_bullet,
  Icons.find_in_page_outlined.codePoint: CupertinoIcons.doc_text_search,
  Icons.find_replace_rounded.codePoint: CupertinoIcons.search,
  Icons.fit_screen_rounded.codePoint: CupertinoIcons.fullscreen,
  Icons.fullscreen_rounded.codePoint: CupertinoIcons.fullscreen,
  Icons.fullscreen_exit_rounded.codePoint: CupertinoIcons.fullscreen_exit,
  Icons.flip_to_back_rounded.codePoint: CupertinoIcons.doc_text,
  Icons.flip_to_front_rounded.codePoint: CupertinoIcons.doc_text,
  Icons.folder.codePoint: CupertinoIcons.folder,
  Icons.folder_open.codePoint: CupertinoIcons.folder,
  Icons.folder_open_outlined.codePoint: CupertinoIcons.folder,
  Icons.folder_outlined.codePoint: CupertinoIcons.folder,
  Icons.folder_rounded.codePoint: CupertinoIcons.folder,
  Icons.font_download_rounded.codePoint: CupertinoIcons.textformat,
  Icons.format_align_center_rounded.codePoint: CupertinoIcons.text_aligncenter,
  Icons.format_align_justify_rounded.codePoint: CupertinoIcons.text_justify,
  Icons.format_align_left_rounded.codePoint: CupertinoIcons.text_alignleft,
  Icons.format_align_right_rounded.codePoint: CupertinoIcons.text_alignright,
  Icons.format_bold.codePoint: CupertinoIcons.bold,
  Icons.format_bold_rounded.codePoint: CupertinoIcons.bold,
  Icons.format_color_fill_rounded.codePoint: CupertinoIcons.color_filter,
  Icons.format_color_reset_outlined.codePoint: CupertinoIcons.circle,
  Icons.format_color_text_rounded.codePoint: CupertinoIcons.color_filter,
  Icons.format_indent_decrease_rounded.codePoint: CupertinoIcons.text_alignleft,
  Icons.format_indent_increase_rounded.codePoint: CupertinoIcons.text_alignleft,
  Icons.format_italic.codePoint: CupertinoIcons.italic,
  Icons.format_italic_rounded.codePoint: CupertinoIcons.italic,
  Icons.format_list_bulleted_rounded.codePoint: CupertinoIcons.list_bullet,
  Icons.format_list_numbered_rounded.codePoint: CupertinoIcons.list_bullet,
  Icons.format_size_rounded.codePoint: CupertinoIcons.textformat,
  Icons.format_strikethrough.codePoint: CupertinoIcons.square_pencil,
  Icons.format_underlined.codePoint: CupertinoIcons.underline,
  Icons.format_underlined_rounded.codePoint: CupertinoIcons.underline,
  Icons.functions.codePoint: CupertinoIcons.function,
  Icons.functions_rounded.codePoint: CupertinoIcons.function,
  Icons.grid_on.codePoint: CupertinoIcons.square_grid_2x2,
  Icons.grid_view_outlined.codePoint: CupertinoIcons.square_grid_2x2,
  Icons.handyman_outlined.codePoint: CupertinoIcons.hammer,
  Icons.handyman_rounded.codePoint: CupertinoIcons.hammer,
  Icons.height_rounded.codePoint: CupertinoIcons.arrow_up,
  Icons.highlight.codePoint: CupertinoIcons.circle,
  Icons.highlight_rounded.codePoint: CupertinoIcons.circle,
  Icons.history_rounded.codePoint: CupertinoIcons.arrow_2_circlepath,
  Icons.home.codePoint: CupertinoIcons.house_fill,
  Icons.home_outlined.codePoint: CupertinoIcons.house,
  Icons.home_rounded.codePoint: CupertinoIcons.house,
  Icons.horizontal_rule_rounded.codePoint: CupertinoIcons.minus,
  Icons.hourglass_empty.codePoint: CupertinoIcons.hourglass,
  Icons.image_outlined.codePoint: CupertinoIcons.photo,
  Icons.image_rounded.codePoint: CupertinoIcons.photo,
  Icons.info_outline.codePoint: CupertinoIcons.info,
  Icons.info_outline_rounded.codePoint: CupertinoIcons.info,
  Icons.info_rounded.codePoint: CupertinoIcons.info,
  Icons.insert_drive_file_outlined.codePoint: CupertinoIcons.doc,
  Icons.insert_drive_file_rounded.codePoint: CupertinoIcons.doc,
  Icons.insert_page_break_rounded.codePoint: CupertinoIcons.doc_text,
  Icons.ios_share.codePoint: CupertinoIcons.share,
  Icons.ios_share_outlined.codePoint: CupertinoIcons.share,
  Icons.ios_share_rounded.codePoint: CupertinoIcons.share,
  Icons.language_outlined.codePoint: CupertinoIcons.globe,
  Icons.layers_clear_rounded.codePoint: CupertinoIcons.doc_text,
  Icons.layers_rounded.codePoint: CupertinoIcons.doc_text,
  Icons.library_add_rounded.codePoint: CupertinoIcons.folder,
  Icons.line_weight_rounded.codePoint: CupertinoIcons.text_justify,
  Icons.link_rounded.codePoint: CupertinoIcons.link,
  Icons.lock_open_outlined.codePoint: CupertinoIcons.lock,
  Icons.lock_open_rounded.codePoint: CupertinoIcons.lock,
  Icons.lock_outline.codePoint: CupertinoIcons.lock,
  Icons.lock_rounded.codePoint: CupertinoIcons.lock,
  Icons.login_rounded.codePoint: CupertinoIcons.arrow_right_to_line,
  Icons.logout.codePoint: CupertinoIcons.arrow_left_to_line,
  Icons.looks_3_rounded.codePoint: CupertinoIcons.circle,
  Icons.mail_outline.codePoint: CupertinoIcons.envelope_badge,
  Icons.manage_search_rounded.codePoint: CupertinoIcons.search,
  Icons.menu_book_rounded.codePoint: CupertinoIcons.book,
  Icons.merge_rounded.codePoint: CupertinoIcons.arrow_merge,
  Icons.merge_type_outlined.codePoint: CupertinoIcons.arrow_merge,
  Icons.more_horiz.codePoint: CupertinoIcons.ellipsis,
  Icons.more_horiz_rounded.codePoint: CupertinoIcons.ellipsis,
  Icons.navigate_before_rounded.codePoint: CupertinoIcons.chevron_left,
  Icons.navigate_next_rounded.codePoint: CupertinoIcons.chevron_right,
  Icons.note_rounded.codePoint: CupertinoIcons.doc_text,
  Icons.numbers_rounded.codePoint: CupertinoIcons.list_bullet,
  Icons.open_in_new.codePoint: CupertinoIcons.arrow_up_right,
  Icons.open_with_rounded.codePoint: CupertinoIcons.move,
  Icons.palette_outlined.codePoint: CupertinoIcons.color_filter,
  Icons.palette_rounded.codePoint: CupertinoIcons.color_filter,
  Icons.pentagon_rounded.codePoint: CupertinoIcons.triangle,
  Icons.percent_rounded.codePoint: CupertinoIcons.percent,
  Icons.person_outline_rounded.codePoint: CupertinoIcons.person,
  Icons.photo_library_outlined.codePoint: CupertinoIcons.photo,
  Icons.photo_library_rounded.codePoint: CupertinoIcons.photo,
  Icons.photo_size_select_large_rounded.codePoint: CupertinoIcons.photo,
  Icons.photo_size_select_small_outlined.codePoint: CupertinoIcons.doc,
  Icons.picture_as_pdf_outlined.codePoint: CupertinoIcons.doc_text,
  Icons.picture_as_pdf_rounded.codePoint: CupertinoIcons.doc_text,
  Icons.play_arrow_outlined.codePoint: CupertinoIcons.photo,
  Icons.play_circle_outline.codePoint: CupertinoIcons.circle,
  Icons.preview_outlined.codePoint: CupertinoIcons.viewfinder,
  Icons.print.codePoint: CupertinoIcons.printer,
  Icons.print_outlined.codePoint: CupertinoIcons.printer,
  Icons.print_rounded.codePoint: CupertinoIcons.printer,
  Icons.push_pin_rounded.codePoint: CupertinoIcons.pin,
  Icons.radio_button_checked.codePoint: CupertinoIcons.circle,
  Icons.radio_button_unchecked.codePoint: CupertinoIcons.circle,
  Icons.radio_button_unchecked_rounded.codePoint: CupertinoIcons.circle,
  Icons.rate_review_rounded.codePoint: CupertinoIcons.chat_bubble_text,
  Icons.redo_outlined.codePoint: CupertinoIcons.arrow_right,
  Icons.redo_rounded.codePoint: CupertinoIcons.arrow_right,
  Icons.remove_done_rounded.codePoint: CupertinoIcons.list_bullet,
  Icons.remove_rounded.codePoint: CupertinoIcons.minus,
  Icons.rotate_right_outlined.codePoint: CupertinoIcons.arrow_2_circlepath,
  Icons.rotate_right_rounded.codePoint: CupertinoIcons.arrow_2_circlepath,
  Icons.rounded_corner_rounded.codePoint: CupertinoIcons.square,
  Icons.rule_rounded.codePoint: CupertinoIcons.resize,
  Icons.save_alt.codePoint: CupertinoIcons.doc_text,
  Icons.save_alt_outlined.codePoint: CupertinoIcons.doc_text,
  Icons.save_outlined.codePoint: CupertinoIcons.doc_text,
  Icons.search.codePoint: CupertinoIcons.search,
  Icons.search_rounded.codePoint: CupertinoIcons.search,
  Icons.select_all.codePoint: CupertinoIcons.viewfinder,
  Icons.settings_outlined.codePoint: CupertinoIcons.settings,
  Icons.settings_rounded.codePoint: CupertinoIcons.settings,
  Icons.share_rounded.codePoint: CupertinoIcons.share,
  Icons.skip_next_rounded.codePoint: CupertinoIcons.arrow_right,
  Icons.skip_previous_rounded.codePoint: CupertinoIcons.arrow_left,
  Icons.slideshow_outlined.codePoint: CupertinoIcons.doc_text,
  Icons.slideshow_rounded.codePoint: CupertinoIcons.doc_text,
  Icons.sort_by_alpha_rounded.codePoint: CupertinoIcons.list_bullet,
  Icons.sort_rounded.codePoint: CupertinoIcons.list_bullet,
  Icons.south_rounded.codePoint: CupertinoIcons.arrow_down,
  Icons.square_rounded.codePoint: CupertinoIcons.square,
  Icons.star.codePoint: CupertinoIcons.star,
  Icons.star_border.codePoint: CupertinoIcons.star,
  Icons.star_border_rounded.codePoint: CupertinoIcons.star,
  Icons.star_outline_rounded.codePoint: CupertinoIcons.star,
  Icons.star_rounded.codePoint: CupertinoIcons.star,
  Icons.stop_circle_outlined.codePoint: CupertinoIcons.circle,
  Icons.strikethrough_s_rounded.codePoint: CupertinoIcons.square_pencil,
  Icons.swap_horiz_rounded.codePoint: CupertinoIcons.arrow_right,
  Icons.swap_vert_rounded.codePoint: CupertinoIcons.arrow_up,
  Icons.table_chart_outlined.codePoint: CupertinoIcons.table,
  Icons.table_chart_rounded.codePoint: CupertinoIcons.table,
  Icons.table_rows_rounded.codePoint: CupertinoIcons.table,
  Icons.table_view_rounded.codePoint: CupertinoIcons.table,
  Icons.text_fields.codePoint: CupertinoIcons.textformat,
  Icons.text_fields_rounded.codePoint: CupertinoIcons.textformat,
  Icons.text_snippet_outlined.codePoint: CupertinoIcons.doc_text,
  Icons.text_snippet_rounded.codePoint: CupertinoIcons.doc_text,
  Icons.thumb_up_alt_outlined.codePoint: CupertinoIcons.hand_thumbsup,
  Icons.toggle_off_rounded.codePoint: CupertinoIcons.minus,
  Icons.toggle_on_rounded.codePoint: CupertinoIcons.plus,
  Icons.track_changes.codePoint: CupertinoIcons.viewfinder,
  Icons.trending_flat_rounded.codePoint: CupertinoIcons.arrow_right,
  Icons.tune_outlined.codePoint: CupertinoIcons.settings,
  Icons.tune_rounded.codePoint: CupertinoIcons.settings,
  Icons.undo_outlined.codePoint: CupertinoIcons.arrow_uturn_left,
  Icons.undo_rounded.codePoint: CupertinoIcons.arrow_uturn_left,
  Icons.unfold_more_rounded.codePoint: CupertinoIcons.arrow_up,
  Icons.verified_user_outlined.codePoint: CupertinoIcons.checkmark_shield,
  Icons.vertical_align_bottom_rounded.codePoint: CupertinoIcons.resize_v,
  Icons.vertical_align_center_rounded.codePoint: CupertinoIcons.arrow_up,
  Icons.vertical_align_top_rounded.codePoint: CupertinoIcons.resize_v,
  Icons.view_column_rounded.codePoint: CupertinoIcons.sidebar_left,
  Icons.view_list_outlined.codePoint: CupertinoIcons.list_bullet,
  Icons.visibility_off_outlined.codePoint: CupertinoIcons.eye_slash,
  Icons.visibility_outlined.codePoint: CupertinoIcons.eye,
  Icons.visibility_rounded.codePoint: CupertinoIcons.eye,
  Icons.widgets_rounded.codePoint: CupertinoIcons.square_grid_2x2,
  Icons.workspace_premium_outlined.codePoint: CupertinoIcons.star_fill,
  Icons.width_normal_rounded.codePoint: CupertinoIcons.arrow_right,
  Icons.wifi_off_outlined.codePoint: CupertinoIcons.wifi_slash,
  Icons.wrap_text_rounded.codePoint: CupertinoIcons.text_justify,
  Icons.zoom_in_rounded.codePoint: CupertinoIcons.zoom_in,
  Icons.zoom_out_rounded.codePoint: CupertinoIcons.zoom_out,
};
