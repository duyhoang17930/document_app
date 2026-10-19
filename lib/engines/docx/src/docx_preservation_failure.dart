import 'package:document_app/core/document_app_core.dart';
import 'package:xml/xml.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';

/// Local diagnostics retain the original exception. The public representation
/// never prints its message, relationship IDs/targets or document contents.
class PreservationFailure extends StateError {
  PreservationFailure({
    required this.code,
    required this.operation,
    this.part,
    this.element,
    this.expected,
    this.actual,
    this.cause,
    this.originalStack,
  }) : super('DOCX preservation failed');

  final String code, operation;
  final String? part, element;
  final int? expected, actual;
  final Object? cause;
  final StackTrace? originalStack;

  Map<String, Object> get diagnostic => {
    'preservationCode': code,
    'preservationOperation': operation,
    if (part != null) 'part': _publicPart(part!),
    if (element != null) 'element': element!,
    if (expected != null) 'expected': expected!,
    if (actual != null) 'actual': actual!,
    if (cause != null) 'causeType': cause.runtimeType.toString(),
  };

  static String _publicPart(String value) {
    if (value == '[Content_Types].xml' || value == '_rels/.rels') return value;
    return RegExp(
          r'^word/(?:_rels/)?(?:document|styles|numbering|settings|header\d+|footer\d+|footnotes|endnotes|comments|commentsExtended|commentsIds|commentsExtensible)\.xml(?:\.rels)?$',
        ).hasMatch(value)
        ? value
        : 'other-part';
  }

  @override
  String toString() => 'PreservationFailure($code, $operation)';
}

/// Track the precise operation without exposing arbitrary exception messages.
class PreservationContext {
  String operation = 'package', part = '';
  final opening = OoxmlOpenDiagnostics();
  T run<T>(T Function() action) {
    try {
      return action();
    } on PreservationFailure {
      rethrow;
    } catch (error, stack) {
      throw PreservationFailure(
        code:
            opening.code ??
            switch (error) {
              FileTooLargeFailure() => 'resource-limit',
              CorruptFileFailure() => 'corrupt-package',
              XmlParserException() => 'xml-parse',
              FormatException() => 'invalid-format',
              _ => 'other',
            },
        operation: operation,
        part: opening.part ?? (part.isEmpty ? null : part),
        expected: opening.limit,
        actual: opening.measured,
        cause: error,
        originalStack: stack,
      );
    }
  }
}
