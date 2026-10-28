import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/scan/engine_scan.dart';
import 'package:document_app/features/settings/settings.dart';

import '../app.dart';
import '../l10n/app_localizations.dart';
import '../services/local_document_library.dart';
import '../services/new_document_workflow.dart';
import '../services/document_handoff.dart';
import '../services/offline_document_tool_service.dart';
import '../services/support_mail.dart';
import '../services/tool_file_picker.dart';
import '../services/tool_contract.dart';
import '../services/tool_output_store.dart';
import '../services/word_pdf/word_pdf_service.dart';
import '../services/word_pdf/word_pdf_publisher.dart';
import '../services/document_thumbnail_service.dart';
import '../services/word_print_service.dart';
import 'tool_input_args.dart';
import 'file_type_artwork.dart';
import 'scan_ocr_page.dart';
import 'cloud_files_page.dart';
import '../services/cloud_documents.dart';
import 'pdf_password_dialog.dart';
import '../navigation/app_shell.dart';
import '../navigation/tab_scroll_coordinator.dart';
import 'spreadsheet_pdf_options.dart';
import 'word_pdf_dialog_session.dart';
import 'word_print_sheet.dart';
import '../services/pdf_word/pdf_word_service.dart';
import '../services/pdf_word/pdf_word_publisher.dart';
import '../services/pdf_word/pdf_word_task.dart';
import 'pdf_word_progress_dialog.dart';
import 'tool_conversion_progress_page.dart';

export 'tool_input_args.dart';

part 'home_page.dart';
part 'files_page.dart';
part 'tools_page.dart';
part 'tool_input_page.dart';
part 'tool_input_word_pdf.dart';
part 'tool_input_pdf_word.dart';
part 'templates_page.dart';
part 'app_page_widgets.dart';
part 'settings_page.dart';
part 'error_page.dart';
part 'file_actions.dart';
part 'file_picker_page.dart';
part 'home_search_widgets.dart';
part 'home_selection_widgets.dart';
part 'home_recent_widgets.dart';
part 'home_document_widgets.dart';
part 'template_page_widgets.dart';

class DocumentEditorArgs {
  const DocumentEditorArgs({required this.item, this.pdfPassword});

  final FileItem item;
  final String? pdfPassword;
}
