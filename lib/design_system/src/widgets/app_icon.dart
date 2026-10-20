import 'package:flutter/material.dart';
import '../theme/document_colors.dart';

/// Material's bundled rounded glyphs; no external icon font or copied branding.
abstract final class AppIcons {
  static const home = Icons.home_rounded;
  static const files = Icons.folder_rounded;
  static const tools = Icons.handyman_rounded;
  static const templates = Icons.dashboard_rounded;
  static const settings = Icons.settings_rounded;
  static const search = Icons.search_rounded;

  static IconData document(DocumentSemanticColor type) => switch (type) {
    DocumentSemanticColor.word => Icons.description_rounded,
    DocumentSemanticColor.sheet => Icons.table_chart_rounded,
    DocumentSemanticColor.slide => Icons.slideshow_rounded,
    DocumentSemanticColor.pdf => Icons.picture_as_pdf_rounded,
    DocumentSemanticColor.image => Icons.image_rounded,
    DocumentSemanticColor.unknown => Icons.insert_drive_file_rounded,
  };

  static IconData tool(String id, IconData fallback) => switch (id) {
    'wordToPdf' => document(DocumentSemanticColor.word),
    'excelToPdf' => document(DocumentSemanticColor.sheet),
    'pptToPdf' => document(DocumentSemanticColor.slide),
    'pdfToWord' => Icons.text_snippet_rounded,
    'pdfToImage' || 'imageToPdf' => Icons.image_rounded,
    'scan' || 'ocr' => Icons.document_scanner_rounded,
    'merge' => Icons.merge_rounded,
    'split' => Icons.call_split_rounded,
    'lock' => Icons.lock_rounded,
    'unlock' => Icons.lock_open_rounded,
    'sign' => Icons.draw_rounded,
    'annotate' => Icons.edit_note_rounded,
    'print' => Icons.print_rounded,
    'share' => Icons.share_rounded,
    _ => fallback,
  };
}
