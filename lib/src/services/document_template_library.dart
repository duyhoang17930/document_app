import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';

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
    this.sourceAsset,
    this.previewAsset,
  });

  final String id;
  final String title;
  final String fileName;
  final String category;
  final DocumentFileType type;
  final String description;
  final List<String> previewLines;
  final String? sourceAsset;
  final String? previewAsset;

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
      sourceAsset: 'assets/templates/raw/docx/resume-cv.docx',
      previewAsset: 'assets/templates/previews/resume-cv.png',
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
      sourceAsset: 'assets/templates/raw/docx/business-letter.docx',
      previewAsset: 'assets/templates/previews/business-letter.png',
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
      sourceAsset: 'assets/templates/raw/docx/invoice.docx',
      previewAsset: 'assets/templates/previews/docx-invoice.png',
      previewLines: [
        'INVOICE',
        'Consulting services',
        'Subtotal  •  Total due',
      ],
    ),
    LocalTemplateDefinition(
      id: 'financial-summary',
      title: 'Financial summary',
      fileName: 'Financial Summary',
      category: 'Finance',
      type: DocumentFileType.docx,
      description:
          'A concise financial report for sharing key figures and notes.',
      sourceAsset: 'assets/templates/raw/docx/financial-summary.docx',
      previewAsset: 'assets/templates/previews/financial-summary.png',
      previewLines: ['BUSINESS REPORT', 'DATE', 'COURSE TITLE'],
    ),
    LocalTemplateDefinition(
      id: 'financial-plan',
      title: 'Financial plan',
      fileName: 'Financial Plan',
      category: 'Finance',
      type: DocumentFileType.docx,
      description:
          'A structured plan for budgets, milestones, and financial decisions.',
      sourceAsset: 'assets/templates/raw/docx/financial-plan.docx',
      previewAsset: 'assets/templates/previews/financial-plan.png',
      previewLines: ['PROJECT PROPOSAL', 'Date', 'Report Title'],
    ),
    LocalTemplateDefinition(
      id: 'meeting-notes',
      title: 'Meeting notes',
      fileName: 'Meeting Notes',
      category: 'Productivity',
      type: DocumentFileType.docx,
      description:
          'Structured notes with agenda, decisions, action items, and owners.',
      sourceAsset: 'assets/templates/raw/docx/meeting-notes.docx',
      previewAsset: 'assets/templates/previews/meeting-notes.png',
      previewLines: ['MEETING NOTES', 'Agenda', 'Decisions  •  Action items'],
    ),
    LocalTemplateDefinition(
      id: 'team-agenda',
      title: 'Team agenda',
      fileName: 'Team Agenda',
      category: 'Productivity',
      type: DocumentFileType.docx,
      description: 'A reusable agenda for team meetings and follow-up actions.',
      sourceAsset: 'assets/templates/raw/docx/team-agenda.docx',
      previewAsset: 'assets/templates/previews/team-agenda.png',
      previewLines: ['MEETING NOTES', 'Agenda', 'Decisions'],
    ),
    LocalTemplateDefinition(
      id: 'project-agenda',
      title: 'Project agenda',
      fileName: 'Project Agenda',
      category: 'Productivity',
      type: DocumentFileType.docx,
      description:
          'Keep project meetings focused with topics, owners, and next steps.',
      sourceAsset: 'assets/templates/raw/docx/project-agenda.docx',
      previewAsset: 'assets/templates/previews/project-agenda.png',
      previewLines: ['MEETING NOTES', 'Agenda', 'Decisions'],
    ),
    LocalTemplateDefinition(
      id: 'project-proposal-docx',
      title: 'Project proposal',
      fileName: 'Project Proposal',
      category: 'Business',
      type: DocumentFileType.docx,
      description:
          'A concise proposal with objectives, scope, timeline, and investment.',
      sourceAsset: 'assets/templates/raw/docx/project-proposal.docx',
      previewAsset: 'assets/templates/previews/project-proposal-docx.png',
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
      category: 'Business',
      type: DocumentFileType.docx,
      description:
          'A professional report structure with executive summary and findings.',
      sourceAsset: 'assets/templates/raw/docx/report.docx',
      previewAsset: 'assets/templates/previews/report-docx.png',
      previewLines: [
        'BUSINESS REPORT',
        'Executive summary',
        'Findings  •  Recommendations',
      ],
    ),
    LocalTemplateDefinition(
      id: 'modern-resume',
      title: 'Modern resume',
      fileName: 'Modern Resume',
      category: 'Career',
      type: DocumentFileType.docx,
      description:
          'A clean resume layout for highlighting experience and achievements.',
      sourceAsset: 'assets/templates/raw/docx/modern-resume.docx',
      previewAsset: 'assets/templates/previews/modern-resume.png',
      previewLines: ['Alex Morgan', 'OFFICE MANAGER', 'Experience'],
    ),
    LocalTemplateDefinition(
      id: 'cover-letter',
      title: 'Cover letter',
      fileName: 'Cover Letter',
      category: 'Career',
      type: DocumentFileType.docx,
      description:
          'A tailored job application letter with a clear, confident structure.',
      sourceAsset: 'assets/templates/raw/docx/cover-letter.docx',
      previewAsset: 'assets/templates/previews/cover-letter.png',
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
      sourceAsset: 'assets/templates/raw/xlsx/personal-budget.xlsx',
      previewAsset: 'assets/templates/previews/personal-budget.png',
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
      sourceAsset: 'assets/templates/raw/xlsx/business-budget.xlsx',
      previewAsset: 'assets/templates/previews/business-budget.png',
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
      sourceAsset: 'assets/templates/raw/xlsx/expense-tracker.xlsx',
      previewAsset: 'assets/templates/previews/expense-tracker.png',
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
      sourceAsset: 'assets/templates/raw/xlsx/invoice.xlsx',
      previewAsset: 'assets/templates/previews/xlsx-invoice.png',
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
      sourceAsset: 'assets/templates/raw/xlsx/sales-tracker.xlsx',
      previewAsset: 'assets/templates/previews/sales-tracker.png',
      previewLines: [
        'Customer  Product  Revenue',
        'Pipeline and closed sales',
        'Revenue formulas',
      ],
    ),
    LocalTemplateDefinition(
      id: 'weekly-planner',
      title: 'Weekly planner',
      fileName: 'Weekly Planner',
      category: 'Operations',
      type: DocumentFileType.xlsx,
      description:
          'Plan weekly tasks, priorities, owners, and completion status.',
      sourceAsset: 'assets/templates/raw/xlsx/weekly-planner.xlsx',
      previewAsset: 'assets/templates/previews/weekly-planner.png',
      previewLines: [
        'Task  Owner  Status',
        'Milestones and due dates',
        'Progress percentage',
      ],
    ),
    LocalTemplateDefinition(
      id: 'project-tracker',
      title: 'Project tracker',
      fileName: 'Project Tracker',
      category: 'Operations',
      type: DocumentFileType.xlsx,
      description: 'Manage tasks, owners, due dates, status, and progress.',
      sourceAsset: 'assets/templates/raw/xlsx/project-tracker.xlsx',
      previewAsset: 'assets/templates/previews/project-tracker.png',
      previewLines: [
        'Task  Owner  Status',
        'Milestones and due dates',
        'Progress percentage',
      ],
    ),
    LocalTemplateDefinition(
      id: 'sales-dashboard',
      title: 'Sales dashboard',
      fileName: 'Sales Dashboard',
      category: 'Sales',
      type: DocumentFileType.xlsx,
      description:
          'Summarize sales performance with tables, totals, and charts.',
      sourceAsset: 'assets/templates/raw/xlsx/sales-dashboard.xlsx',
      previewAsset: 'assets/templates/previews/sales-dashboard.png',
      previewLines: [
        'Customer  Product  Revenue',
        'Pipeline and closed sales',
        'Revenue formulas',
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
      sourceAsset: 'assets/templates/raw/xlsx/inventory-tracker.xlsx',
      previewAsset: 'assets/templates/previews/inventory-tracker.png',
      previewLines: [
        'SKU  Item  Stock',
        'Reorder level and unit cost',
        'Inventory value formulas',
      ],
    ),
    LocalTemplateDefinition(
      id: 'business-presentation',
      title: 'Education - Lecture',
      fileName: 'Education - Lecture',
      category: 'Education',
      type: DocumentFileType.pptx,
      description:
          'A lecture presentation selected from the bundled raw slide templates.',
      sourceAsset: 'assets/templates/raw/pptx/education-lecture.pptx',
      previewAsset: 'assets/templates/previews/business-presentation.png',
      previewLines: [
        'Science Lesson',
        'Here is where your presentation begins',
        'Education',
      ],
    ),
    LocalTemplateDefinition(
      id: 'project-proposal-pptx',
      title: 'Education - Research',
      fileName: 'Education - Research',
      category: 'Education',
      type: DocumentFileType.pptx,
      description:
          'A research presentation selected from the bundled raw slide templates.',
      sourceAsset: 'assets/templates/raw/pptx/education-research.pptx',
      previewAsset: 'assets/templates/previews/project-proposal-pptx.png',
      previewLines: [
        'Research Report',
        'Findings and recommendations',
        'Education',
      ],
    ),
    LocalTemplateDefinition(
      id: 'company-profile',
      title: 'Education - School',
      fileName: 'Education - School',
      category: 'Education',
      type: DocumentFileType.pptx,
      description:
          'A school presentation selected from the bundled raw slide templates.',
      sourceAsset: 'assets/templates/raw/pptx/education-school.pptx',
      previewAsset: 'assets/templates/previews/company-profile.png',
      previewLines: [
        'SKETCHNOTES LESSON',
        'Here is where your presentation begins',
        'Education',
      ],
    ),
    LocalTemplateDefinition(
      id: 'quarterly-report',
      title: 'Event - Wedding',
      fileName: 'Event - Wedding',
      category: 'Event',
      type: DocumentFileType.pptx,
      description:
          'A floral wedding presentation selected from the bundled raw slide templates.',
      sourceAsset: 'assets/templates/raw/pptx/event-wedding.pptx',
      previewAsset: 'assets/templates/previews/quarterly-report.png',
      previewLines: [
        'Floral Wedding',
        'Here is where your presentation begins',
        'Event',
      ],
    ),
    LocalTemplateDefinition(
      id: 'pitch-deck',
      title: 'Event - Holy',
      fileName: 'Event - Holy',
      category: 'Event',
      type: DocumentFileType.pptx,
      description:
          'A celebration presentation selected from the bundled raw slide templates.',
      sourceAsset: 'assets/templates/raw/pptx/event-holy.pptx',
      previewAsset: 'assets/templates/previews/pitch-deck.png',
      previewLines: ['Holy', 'Here is where your presentation begins', 'Event'],
    ),
    LocalTemplateDefinition(
      id: 'event-celebration',
      title: 'Event - Celebration',
      fileName: 'Event - Celebration',
      category: 'Event',
      type: DocumentFileType.pptx,
      description:
          'A polished event presentation for planning and announcements.',
      sourceAsset: 'assets/templates/raw/pptx/event-celebration.pptx',
      previewAsset: 'assets/templates/previews/event-celebration.png',
      previewLines: ['Holy', 'Presenter Name', 'Event'],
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
      'financial-summary' => LocalDocumentFactory.docxTemplate('report-docx'),
      'financial-plan' => LocalDocumentFactory.docxTemplate(
        'project-proposal-docx',
      ),
      'meeting-notes' => LocalDocumentFactory.docxTemplate(id),
      'team-agenda' ||
      'project-agenda' => LocalDocumentFactory.docxTemplate('meeting-notes'),
      'project-proposal-docx' => LocalDocumentFactory.docxTemplate(id),
      'report-docx' => LocalDocumentFactory.docxTemplate(id),
      'cover-letter' => LocalDocumentFactory.docxTemplate(id),
      'modern-resume' => LocalDocumentFactory.docxTemplate('resume-cv'),
      'personal-budget' ||
      'business-budget' ||
      'expense-tracker' ||
      'xlsx-invoice' ||
      'sales-tracker' ||
      'sales-dashboard' ||
      'project-tracker' ||
      'inventory-tracker' ||
      'weekly-planner' => LocalDocumentFactory.xlsxTemplate('sales-tracker'),
      'business-presentation' ||
      'project-proposal-pptx' ||
      'company-profile' ||
      'quarterly-report' ||
      'pitch-deck' => LocalDocumentFactory.pptxTemplate(id),
      'event-celebration' => LocalDocumentFactory.pptxTemplate('pitch-deck'),
      _ => throw ArgumentError.value(id, 'id', 'Unknown template'),
    };
  }

  static Future<Uint8List?> assetBytes(String id) async {
    final asset = definition(id).sourceAsset;
    if (asset == null) return null;
    try {
      final data = await rootBundle.load(asset);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } on Object {
      return null;
    }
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
