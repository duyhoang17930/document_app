import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:document_app/core/document_app_core.dart';

part 'local_document_factory.dart';

/// Metadata for an offline template available in the template browser.
final class LocalTemplateDefinition {
  const LocalTemplateDefinition({
    required this.id,
    required this.title,
    required this.fileName,
    required this.category,
    required this.type,
    required this.description,
    required this.previewLines,
  });

  final String id;
  final String title;
  final String fileName;
  final String category;
  final DocumentFileType type;
  final String description;
  final List<String> previewLines;

  String get extension => type.extension;
}

/// Catalog and generators for documents shipped inside the application.
///
/// The catalog has no network or cloud dependency. Each generated document is
/// built into a new byte array; the source definition is immutable and is
/// never opened for writing.
final class LocalDocumentTemplateLibrary {
  const LocalDocumentTemplateLibrary._();

  static const definitions = <LocalTemplateDefinition>[
    LocalTemplateDefinition(
      id: 'resume-cv',
      title: 'Resume / CV',
      fileName: 'Resume - CV',
      category: 'Career',
      type: DocumentFileType.docx,
      description:
          'A polished one-page resume with profile, experience, and skills.',
      previewLines: [
        'Alex Morgan',
        'Professional summary',
        'Experience  •  Skills',
      ],
    ),
    LocalTemplateDefinition(
      id: 'business-letter',
      title: 'Business letter',
      fileName: 'Business Letter',
      category: 'Business',
      type: DocumentFileType.docx,
      description:
          'A formal letter layout with date, recipient, subject, and signature.',
      previewLines: [
        'Northstar Labs',
        'Subject: Partnership update',
        'Dear Jordan,',
      ],
    ),
    LocalTemplateDefinition(
      id: 'docx-invoice',
      title: 'Invoice',
      fileName: 'Invoice',
      category: 'Finance',
      type: DocumentFileType.docx,
      description:
          'A client-ready invoice with line items, totals, and payment terms.',
      previewLines: [
        'INVOICE',
        'Consulting services',
        'Subtotal  •  Total due',
      ],
    ),
    LocalTemplateDefinition(
      id: 'meeting-notes',
      title: 'Meeting notes',
      fileName: 'Meeting Notes',
      category: 'Productivity',
      type: DocumentFileType.docx,
      description:
          'Structured notes with agenda, decisions, action items, and owners.',
      previewLines: ['MEETING NOTES', 'Agenda', 'Decisions  •  Action items'],
    ),
    LocalTemplateDefinition(
      id: 'project-proposal-docx',
      title: 'Project proposal',
      fileName: 'Project Proposal',
      category: 'Business',
      type: DocumentFileType.docx,
      description:
          'A concise proposal with objectives, scope, timeline, and investment.',
      previewLines: [
        'PROJECT PROPOSAL',
        'Objectives and scope',
        'Timeline  •  Investment',
      ],
    ),
    LocalTemplateDefinition(
      id: 'report-docx',
      title: 'Report',
      fileName: 'Business Report',
      category: 'Reporting',
      type: DocumentFileType.docx,
      description:
          'A professional report structure with executive summary and findings.',
      previewLines: [
        'BUSINESS REPORT',
        'Executive summary',
        'Findings  •  Recommendations',
      ],
    ),
    LocalTemplateDefinition(
      id: 'cover-letter',
      title: 'Cover letter',
      fileName: 'Cover Letter',
      category: 'Career',
      type: DocumentFileType.docx,
      description:
          'A tailored job application letter with a clear, confident structure.',
      previewLines: [
        'Alex Morgan',
        'Dear Hiring Manager,',
        'Why I am a strong fit',
      ],
    ),
    LocalTemplateDefinition(
      id: 'personal-budget',
      title: 'Personal budget',
      fileName: 'Personal Budget',
      category: 'Finance',
      type: DocumentFileType.xlsx,
      description:
          'Plan and compare monthly household income, spending, and variance.',
      previewLines: [
        'Category  Planned  Actual',
        'Housing  •  Food  •  Transport',
        'Total and variance formulas',
      ],
    ),
    LocalTemplateDefinition(
      id: 'business-budget',
      title: 'Business budget',
      fileName: 'Business Budget',
      category: 'Finance',
      type: DocumentFileType.xlsx,
      description:
          'Track department budgets, actual spend, and remaining allocation.',
      previewLines: [
        'Department  Budget  Actual',
        'Operations  •  Marketing',
        'Total budget formulas',
      ],
    ),
    LocalTemplateDefinition(
      id: 'expense-tracker',
      title: 'Expense tracker',
      fileName: 'Expense Tracker',
      category: 'Finance',
      type: DocumentFileType.xlsx,
      description:
          'Log expenses by date, category, payment method, and amount.',
      previewLines: [
        'Date  Category  Amount',
        'Travel  •  Meals  •  Software',
        'Running total',
      ],
    ),
    LocalTemplateDefinition(
      id: 'xlsx-invoice',
      title: 'Invoice',
      fileName: 'Spreadsheet Invoice',
      category: 'Sales',
      type: DocumentFileType.xlsx,
      description:
          'A formula-driven invoice with quantity, price, tax, and total.',
      previewLines: [
        'Item  Qty  Unit price',
        'Service line items',
        'Subtotal  •  Tax  •  Total',
      ],
    ),
    LocalTemplateDefinition(
      id: 'sales-tracker',
      title: 'Sales tracker',
      fileName: 'Sales Tracker',
      category: 'Sales',
      type: DocumentFileType.xlsx,
      description:
          'Monitor customers, products, quantity, revenue, and sales status.',
      previewLines: [
        'Customer  Product  Revenue',
        'Pipeline and closed sales',
        'Revenue formulas',
      ],
    ),
    LocalTemplateDefinition(
      id: 'project-tracker',
      title: 'Project tracker',
      fileName: 'Project Tracker',
      category: 'Operations',
      type: DocumentFileType.xlsx,
      description: 'Manage tasks, owners, due dates, status, and progress.',
      previewLines: [
        'Task  Owner  Status',
        'Milestones and due dates',
        'Progress percentage',
      ],
    ),
    LocalTemplateDefinition(
      id: 'inventory-tracker',
      title: 'Inventory tracker',
      fileName: 'Inventory Tracker',
      category: 'Operations',
      type: DocumentFileType.xlsx,
      description:
          'Track stock levels, reorder points, unit costs, and inventory value.',
      previewLines: [
        'SKU  Item  Stock',
        'Reorder level and unit cost',
        'Inventory value formulas',
      ],
    ),
    LocalTemplateDefinition(
      id: 'business-presentation',
      title: 'Business presentation',
      fileName: 'Business Presentation',
      category: 'Presentation',
      type: DocumentFileType.pptx,
      description:
          'A focused presentation for business updates and stakeholder meetings.',
      previewLines: [
        'Business update',
        'Highlights and priorities',
        'Next steps',
      ],
    ),
    LocalTemplateDefinition(
      id: 'project-proposal-pptx',
      title: 'Project proposal',
      fileName: 'Project Proposal Deck',
      category: 'Presentation',
      type: DocumentFileType.pptx,
      description:
          'A persuasive project deck with problem, approach, plan, and ask.',
      previewLines: [
        'Project proposal',
        'The opportunity',
        'Plan and investment',
      ],
    ),
    LocalTemplateDefinition(
      id: 'company-profile',
      title: 'Company profile',
      fileName: 'Company Profile',
      category: 'Presentation',
      type: DocumentFileType.pptx,
      description:
          'Introduce a company with mission, capabilities, proof, and contact.',
      previewLines: ['Northstar Labs', 'Who we are', 'Capabilities and proof'],
    ),
    LocalTemplateDefinition(
      id: 'quarterly-report',
      title: 'Quarterly report',
      fileName: 'Quarterly Report',
      category: 'Reporting',
      type: DocumentFileType.pptx,
      description:
          'A quarterly business review with performance and priorities.',
      previewLines: [
        'Q3 business review',
        'Performance snapshot',
        'Priorities for Q4',
      ],
    ),
    LocalTemplateDefinition(
      id: 'pitch-deck',
      title: 'Pitch deck',
      fileName: 'Pitch Deck',
      category: 'Presentation',
      type: DocumentFileType.pptx,
      description:
          'A clean investor or partner pitch structure with a clear narrative.',
      previewLines: [
        'The next big idea',
        'Market and solution',
        'Traction and ask',
      ],
    ),
  ];

  static LocalTemplateDefinition definition(String id) =>
      definitions.firstWhere(
        (template) => template.id == id,
        orElse: () => throw ArgumentError.value(id, 'id', 'Unknown template'),
      );

  static Uint8List bytes(String id) {
    return switch (id) {
      'resume-cv' => LocalDocumentFactory.docxTemplate(id),
      'business-letter' => LocalDocumentFactory.docxTemplate(id),
      'docx-invoice' => LocalDocumentFactory.docxTemplate(id),
      'meeting-notes' => LocalDocumentFactory.docxTemplate(id),
      'project-proposal-docx' => LocalDocumentFactory.docxTemplate(id),
      'report-docx' => LocalDocumentFactory.docxTemplate(id),
      'cover-letter' => LocalDocumentFactory.docxTemplate(id),
      'personal-budget' ||
      'business-budget' ||
      'expense-tracker' ||
      'xlsx-invoice' ||
      'sales-tracker' ||
      'project-tracker' ||
      'inventory-tracker' => LocalDocumentFactory.xlsxTemplate(id),
      'business-presentation' ||
      'project-proposal-pptx' ||
      'company-profile' ||
      'quarterly-report' ||
      'pitch-deck' => LocalDocumentFactory.pptxTemplate(id),
      _ => throw ArgumentError.value(id, 'id', 'Unknown template'),
    };
  }
}

/// Generates valid, self-contained Office Open XML packages.
final class _XlsxRow {
  const _XlsxRow(this.cells);

  final List<_XlsxCell> cells;
}

final class _XlsxCell {
  const _XlsxCell(this.value, {this.style = 0, this.formula});

  final String value;
  final int style;
  final String? formula;
}

_XlsxRow _xlsxRow(
  List<String> values, {
  List<int>? styles,
  List<String>? cachedValues,
}) => _XlsxRow([
  for (var index = 0; index < values.length; index++)
    _XlsxCell(
      values[index].startsWith('=')
          ? cachedValues != null && index < cachedValues.length
                ? cachedValues[index]
                : _formulaValue(values[index])
          : values[index],
      style: styles != null && index < styles.length ? styles[index] : 0,
      formula: values[index].startsWith('=')
          ? values[index].substring(1)
          : null,
    ),
]);

String _formulaValue(String formula) {
  return switch (formula) {
    '=B3-C3' => '20',
    '=B4-C4' => '40',
    '=B5-C5' => '-25',
    '=B6-C6' => '0',
    '=B7-C7' => '35',
    '=SUM(B3:B6)' => '2550',
    '=SUM(C3:C6)' => '2515',
    '=SUM(B3:B5)' => '54000',
    '=SUM(C3:C5)' => '50200',
    '=D3*E3' => '18000',
    '=D4*E4' => '1800',
    '=SUM(D3:D5)' => '595',
    '=B3*C3' => '1200',
    '=B4*C4' => '1200',
    '=SUM(D3:D4)' => '2400',
    '=D5*8%' => '192',
    '=D5+D6' => '2592',
    '=SUM(F3:F4)' => '19800',
    '=D3*F3' => '540',
    '=D4*F4' => '61.6',
    '=SUM(G3:G4)' => '601.6',
    _ => '0',
  };
}
