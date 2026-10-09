import 'package:flutter/widgets.dart';

import '../editing/edit_command.dart';
import '../models/document_file_type.dart';

abstract interface class DocumentEngine<Model> {
  DocumentFileType get fileType;

  Future<Model> open(Uri source, {String? password});

  Widget buildViewer(Model model);

  void perform(EditCommand command, Model model);

  Future<void> save(Model model, Uri target);

  Future<Uri> export(Model model, String format);
}
