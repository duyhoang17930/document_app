import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:document_app/core/document_app_core.dart';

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
final class LocalDocumentFactory {
  const LocalDocumentFactory._();

  static Uint8List docx({String text = 'New document'}) => _docx(
    title: text,
    blocks: <String>[_paragraph(text, style: 'Title')],
  );

  static Uint8List docxTemplate(String id) {
    final content = switch (id) {
      'resume-cv' => _docx(
        title: 'Resume / CV',
        blocks: [
          _paragraph('Alex Morgan', style: 'Title'),
          _paragraph(
            'Product Operations Manager  |  alex.morgan@example.com  |  +1 555 010 2040',
            align: 'center',
          ),
          _paragraph('Professional summary', style: 'Heading1'),
          _paragraph(
            'Operations leader with 8+ years of experience improving customer journeys, team performance, and measurable business outcomes.',
          ),
          _paragraph('Experience', style: 'Heading1'),
          _paragraph(
            'Senior Operations Manager  |  Northstar Labs  |  2021–Present',
            bold: true,
          ),
          _bullet(
            'Reduced service response time by 32% through workflow redesign.',
          ),
          _bullet(
            'Built a cross-functional planning rhythm for a 40-person organization.',
          ),
          _paragraph(
            'Operations Lead  |  Harbor Group  |  2017–2021',
            bold: true,
          ),
          _bullet(
            'Launched reporting standards used by sales, finance, and support teams.',
          ),
          _paragraph('Skills', style: 'Heading1'),
          _paragraph(
            'Program management  •  Process design  •  Data analysis  •  Stakeholder communication',
          ),
        ],
      ),
      'business-letter' => _docx(
        title: 'Business letter',
        blocks: [
          _paragraph('Northstar Labs', style: 'Title'),
          _paragraph(
            '120 Market Street  |  San Francisco, CA 94105  |  hello@northstarlabs.example',
            align: 'center',
          ),
          _paragraph('October 14, 2026'),
          _paragraph(
            'Jordan Lee\nDirector of Partnerships\nHarbor Group\n80 River Road\nAustin, TX 78701',
          ),
          _paragraph('Subject: Partnership update', style: 'Heading1'),
          _paragraph('Dear Jordan,'),
          _paragraph(
            'Thank you for the thoughtful conversation about our partnership. We are pleased to share the next steps and would welcome your feedback on the proposed timeline.',
          ),
          _paragraph(
            'Please let me know if Tuesday, October 20 works for a working session. We look forward to building a practical plan together.',
          ),
          _paragraph('Sincerely,\nAlex Morgan\nHead of Partnerships'),
        ],
      ),
      'docx-invoice' => _docx(
        title: 'Invoice',
        blocks: [
          _paragraph('INVOICE', style: 'Title'),
          _paragraph(
            'Invoice #1042  |  October 14, 2026  |  Due November 13, 2026',
            align: 'right',
          ),
          _paragraph('From', style: 'Heading2'),
          _paragraph(
            'Northstar Labs\n120 Market Street\nhello@northstarlabs.example',
          ),
          _paragraph('Bill to', style: 'Heading2'),
          _paragraph(
            'Harbor Group\n80 River Road\naccounts@harborgroup.example',
          ),
          _table(
            const ['Description', 'Qty', 'Unit price', 'Amount'],
            const [
              ['Discovery workshop', '1', '\$1,200.00', '\$1,200.00'],
              ['Implementation support', '8', '\$150.00', '\$1,200.00'],
            ],
          ),
          _paragraph(
            'Subtotal:  \$2,400.00\nTax:  \$192.00\nTOTAL DUE:  \$2,592.00',
            align: 'right',
            bold: true,
          ),
          _paragraph('Payment terms: Net 30. Thank you for your business.'),
        ],
      ),
      'meeting-notes' => _docx(
        title: 'Meeting notes',
        blocks: [
          _paragraph('MEETING NOTES', style: 'Title'),
          _table(
            const ['Meeting', 'Date', 'Owner'],
            const [
              ['Q4 planning', 'October 14, 2026', 'Alex Morgan'],
            ],
          ),
          _paragraph('Agenda', style: 'Heading1'),
          _bullet('Review current-quarter outcomes'),
          _bullet('Confirm Q4 priorities and owners'),
          _bullet('Identify risks and decisions needed'),
          _paragraph('Decisions', style: 'Heading1'),
          _paragraph(
            '1. Prioritize customer onboarding improvements.\n2. Publish the operating dashboard every Friday.',
          ),
          _paragraph('Action items', style: 'Heading1'),
          _table(
            const ['Action', 'Owner', 'Due'],
            const [
              ['Draft onboarding brief', 'Jordan', 'Oct 20'],
              ['Confirm dashboard metrics', 'Taylor', 'Oct 22'],
            ],
          ),
          _paragraph('Open questions', style: 'Heading1'),
          _paragraph('Capture unresolved questions and follow-ups here.'),
        ],
      ),
      'project-proposal-docx' => _docx(
        title: 'Project proposal',
        blocks: [
          _paragraph('PROJECT PROPOSAL', style: 'Title'),
          _paragraph(
            'Customer onboarding improvement program  |  Prepared for Harbor Group  |  October 2026',
            align: 'center',
          ),
          _paragraph('Executive summary', style: 'Heading1'),
          _paragraph(
            'This proposal outlines a six-week program to reduce onboarding friction, improve activation, and create a repeatable customer handoff.',
          ),
          _paragraph('Objectives and scope', style: 'Heading1'),
          _bullet(
            'Map the current onboarding journey and identify high-impact gaps.',
          ),
          _bullet('Design and test a simplified first-week experience.'),
          _bullet('Deliver an operating playbook and measurement dashboard.'),
          _paragraph('Timeline', style: 'Heading1'),
          _table(
            const ['Phase', 'Weeks', 'Deliverable'],
            const [
              ['Discover', '1–2', 'Journey map and baseline'],
              ['Design', '3–4', 'Prototype and test results'],
              ['Launch', '5–6', 'Playbook and dashboard'],
            ],
          ),
          _paragraph('Investment', style: 'Heading1'),
          _paragraph(
            'Fixed project fee: \$18,000. Travel and third-party costs are excluded.',
          ),
        ],
      ),
      'report-docx' => _docx(
        title: 'Business report',
        blocks: [
          _paragraph('BUSINESS REPORT', style: 'Title'),
          _paragraph(
            'Customer onboarding performance  |  Q3 2026',
            align: 'center',
          ),
          _paragraph('Executive summary', style: 'Heading1'),
          _paragraph(
            'Activation improved during Q3, while response time and handoff consistency remain the strongest opportunities for the next quarter.',
          ),
          _paragraph('Key findings', style: 'Heading1'),
          _bullet(
            'Activation increased from 61% to 68% after the guided setup refresh.',
          ),
          _bullet(
            'Median first response time is 14 hours against a 12-hour target.',
          ),
          _bullet('Three handoff steps create avoidable customer wait time.'),
          _paragraph('Recommendations', style: 'Heading1'),
          _table(
            const ['Priority', 'Recommendation', 'Owner'],
            const [
              ['High', 'Automate setup reminders', 'Product'],
              ['High', 'Standardize handoff checklist', 'Operations'],
              ['Medium', 'Review weekly activation cohort', 'Analytics'],
            ],
          ),
          _paragraph('Appendix', style: 'Heading1'),
          _paragraph(
            'Add supporting data, definitions, and source notes here.',
          ),
        ],
      ),
      'cover-letter' => _docx(
        title: 'Cover letter',
        blocks: [
          _paragraph('Alex Morgan', style: 'Title'),
          _paragraph(
            'alex.morgan@example.com  |  +1 555 010 2040  |  San Francisco, CA',
            align: 'center',
          ),
          _paragraph('October 14, 2026'),
          _paragraph('Dear Hiring Manager,'),
          _paragraph(
            'I am excited to apply for the Product Operations Manager position. I bring a practical mix of process design, cross-functional leadership, and customer-focused measurement.',
          ),
          _paragraph(
            'In my current role, I redesigned operating workflows that reduced service response time by 32% and gave leaders a clearer view of weekly priorities. I would bring the same bias toward clarity, momentum, and measurable outcomes to your team.',
          ),
          _paragraph(
            'Thank you for your consideration. I would welcome the opportunity to discuss how I can contribute.',
          ),
          _paragraph('Sincerely,\nAlex Morgan'),
        ],
      ),
      _ => throw ArgumentError.value(id, 'id', 'Unknown DOCX template'),
    };
    return content;
  }

  static Uint8List xlsx() => _xlsx(sheetName: 'Sheet 1', rows: []);

  static Uint8List xlsxTemplate(String id) {
    final sheet = switch (id) {
      'personal-budget' => _xlsx(
        sheetName: 'Personal Budget',
        rows: [
          _xlsxRow(['PERSONAL BUDGET', '', '', ''], styles: [1, 1, 1, 1]),
          _xlsxRow(
            ['Category', 'Planned', 'Actual', 'Variance'],
            styles: [1, 1, 1, 1],
          ),
          _xlsxRow(['Housing', '1200', '1180', '=B3-C3'], styles: [0, 2, 2, 2]),
          _xlsxRow(['Food', '500', '460', '=B4-C4'], styles: [0, 2, 2, 2]),
          _xlsxRow(['Transport', '250', '275', '=B5-C5'], styles: [0, 2, 2, 2]),
          _xlsxRow(['Savings', '600', '600', '=B6-C6'], styles: [0, 2, 2, 2]),
          _xlsxRow(
            ['TOTAL', '=SUM(B3:B6)', '=SUM(C3:C6)', '=B7-C7'],
            styles: [1, 2, 2, 2],
          ),
        ],
      ),
      'business-budget' => _xlsx(
        sheetName: 'Business Budget',
        rows: [
          _xlsxRow(['BUSINESS BUDGET', '', '', ''], styles: [1, 1, 1, 1]),
          _xlsxRow(
            ['Department', 'Budget', 'Actual', 'Remaining'],
            styles: [1, 1, 1, 1],
          ),
          _xlsxRow(
            ['Operations', '24000', '22800', '=B3-C3'],
            styles: [0, 2, 2, 2],
            cachedValues: ['', '', '', '1200'],
          ),
          _xlsxRow(
            ['Marketing', '12000', '9800', '=B4-C4'],
            styles: [0, 2, 2, 2],
            cachedValues: ['', '', '', '2200'],
          ),
          _xlsxRow(
            ['People', '18000', '17600', '=B5-C5'],
            styles: [0, 2, 2, 2],
            cachedValues: ['', '', '', '400'],
          ),
          _xlsxRow(
            ['TOTAL', '=SUM(B3:B5)', '=SUM(C3:C5)', '=B6-C6'],
            styles: [1, 2, 2, 2],
            cachedValues: ['', '54000', '50200', '3800'],
          ),
        ],
      ),
      'expense-tracker' => _xlsx(
        sheetName: 'Expenses',
        rows: [
          _xlsxRow(
            ['EXPENSE TRACKER', '', '', '', ''],
            styles: [1, 1, 1, 1, 1],
          ),
          _xlsxRow(
            ['Date', 'Category', 'Description', 'Amount', 'Payment method'],
            styles: [1, 1, 1, 1, 1],
          ),
          _xlsxRow(
            ['2026-10-02', 'Travel', 'Client visit', '320', 'Card'],
            styles: [0, 0, 0, 2, 0],
          ),
          _xlsxRow(
            [
              '2026-10-08',
              'Software',
              'Annual license',
              '180',
              'Bank transfer',
            ],
            styles: [0, 0, 0, 2, 0],
          ),
          _xlsxRow(
            ['2026-10-12', 'Meals', 'Team lunch', '95', 'Card'],
            styles: [0, 0, 0, 2, 0],
          ),
          _xlsxRow(
            ['TOTAL', '', '', '=SUM(D3:D5)', ''],
            styles: [1, 0, 0, 2, 0],
          ),
        ],
      ),
      'xlsx-invoice' => _xlsx(
        sheetName: 'Invoice',
        rows: [
          _xlsxRow(['INVOICE #1042', '', '', '', ''], styles: [1, 1, 1, 1, 1]),
          _xlsxRow(
            ['Description', 'Qty', 'Unit price', 'Amount', ''],
            styles: [1, 1, 1, 1, 1],
          ),
          _xlsxRow(
            ['Discovery workshop', '1', '1200', '=B3*C3', ''],
            styles: [0, 0, 2, 2, 0],
          ),
          _xlsxRow(
            ['Implementation support', '8', '150', '=B4*C4', ''],
            styles: [0, 0, 2, 2, 0],
          ),
          _xlsxRow(
            ['Subtotal', '', '', '=SUM(D3:D4)', ''],
            styles: [1, 0, 0, 2, 0],
          ),
          _xlsxRow(['Tax 8%', '', '', '=D5*8%', ''], styles: [0, 0, 0, 2, 0]),
          _xlsxRow(['TOTAL', '', '', '=D5+D6', ''], styles: [1, 0, 0, 2, 0]),
        ],
      ),
      'sales-tracker' => _xlsx(
        sheetName: 'Sales',
        rows: [
          _xlsxRow(
            ['SALES TRACKER', '', '', '', '', ''],
            styles: [1, 1, 1, 1, 1, 1],
          ),
          _xlsxRow(
            ['Date', 'Customer', 'Product', 'Qty', 'Unit price', 'Revenue'],
            styles: [1, 1, 1, 1, 1, 1],
          ),
          _xlsxRow(
            [
              '2026-10-03',
              'Harbor Group',
              'Onboarding program',
              '1',
              '18000',
              '=D3*E3',
            ],
            styles: [0, 0, 0, 0, 2, 2],
          ),
          _xlsxRow(
            [
              '2026-10-09',
              'Northwind Co.',
              'Advisory hours',
              '12',
              '150',
              '=D4*E4',
            ],
            styles: [0, 0, 0, 0, 2, 2],
          ),
          _xlsxRow(
            ['TOTAL REVENUE', '', '', '', '', '=SUM(F3:F4)'],
            styles: [1, 0, 0, 0, 0, 2],
          ),
        ],
      ),
      'project-tracker' => _xlsx(
        sheetName: 'Projects',
        rows: [
          _xlsxRow(
            ['PROJECT TRACKER', '', '', '', '', ''],
            styles: [1, 1, 1, 1, 1, 1],
          ),
          _xlsxRow(
            ['Task', 'Owner', 'Status', 'Due date', 'Progress', 'Notes'],
            styles: [1, 1, 1, 1, 1, 1],
          ),
          _xlsxRow(
            [
              'Confirm requirements',
              'Jordan',
              'Done',
              '2026-10-16',
              '1',
              'Approved by client',
            ],
            styles: [0, 0, 0, 0, 3, 0],
          ),
          _xlsxRow(
            [
              'Build prototype',
              'Taylor',
              'In progress',
              '2026-10-24',
              '0.6',
              'Usability review next',
            ],
            styles: [0, 0, 0, 0, 3, 0],
          ),
          _xlsxRow(
            [
              'Prepare launch plan',
              'Alex',
              'Not started',
              '2026-10-31',
              '0',
              '',
            ],
            styles: [0, 0, 0, 0, 3, 0],
          ),
        ],
      ),
      'inventory-tracker' => _xlsx(
        sheetName: 'Inventory',
        rows: [
          _xlsxRow(
            ['INVENTORY TRACKER', '', '', '', '', '', ''],
            styles: [1, 1, 1, 1, 1, 1, 1],
          ),
          _xlsxRow(
            [
              'SKU',
              'Item',
              'Category',
              'Stock',
              'Reorder level',
              'Unit cost',
              'Value',
            ],
            styles: [1, 1, 1, 1, 1, 1, 1],
          ),
          _xlsxRow(
            [
              'SKU-1001',
              'Notebook',
              'Stationery',
              '120',
              '40',
              '4.5',
              '=D3*F3',
            ],
            styles: [0, 0, 0, 0, 0, 2, 2],
          ),
          _xlsxRow(
            [
              'SKU-1002',
              'Shipping box',
              'Packaging',
              '28',
              '30',
              '2.2',
              '=D4*F4',
            ],
            styles: [0, 0, 0, 0, 0, 2, 2],
          ),
          _xlsxRow(
            ['TOTAL VALUE', '', '', '', '', '', '=SUM(G3:G4)'],
            styles: [1, 0, 0, 0, 0, 0, 2],
          ),
        ],
      ),
      _ => throw ArgumentError.value(id, 'id', 'Unknown XLSX template'),
    };
    return sheet;
  }

  static Uint8List pptx({String text = 'New presentation'}) => _pptx([
    (
      title: text,
      bullets: const ['A clean starting point', 'Add your next idea here'],
    ),
  ]);

  static Uint8List pptxTemplate(String id) {
    final slides = switch (id) {
      'business-presentation' => const [
        (
          title: 'Business update',
          bullets: [
            'Highlights from the quarter',
            'What changed and why',
            'Next steps for the team',
          ],
        ),
        (
          title: 'Performance snapshot',
          bullets: [
            'Activation: 68%',
            'Response time: 14 hours',
            'Customer satisfaction: 4.6 / 5',
          ],
        ),
        (
          title: 'Priorities',
          bullets: [
            'Simplify onboarding',
            'Improve reporting rhythm',
            'Invest in customer education',
          ],
        ),
      ],
      'project-proposal-pptx' => const [
        (
          title: 'Project proposal',
          bullets: [
            'Customer onboarding improvement program',
            'Prepared for Harbor Group',
            'October 2026',
          ],
        ),
        (
          title: 'The opportunity',
          bullets: [
            'Customers wait too long for first value',
            'Handoffs create avoidable friction',
            'A focused six-week program can improve activation',
          ],
        ),
        (
          title: 'Plan and investment',
          bullets: [
            'Discover, design, and launch',
            'Six weeks with measurable milestones',
            'Fixed project fee: \$18,000',
          ],
        ),
      ],
      'company-profile' => const [
        (
          title: 'Northstar Labs',
          bullets: [
            'Practical operations for growing teams',
            'Clear systems. Better customer outcomes.',
          ],
        ),
        (
          title: 'Who we are',
          bullets: [
            'Operations and product specialists',
            'Experience across SaaS and services',
            'Partner-led delivery model',
          ],
        ),
        (
          title: 'Capabilities and proof',
          bullets: [
            'Workflow redesign',
            'Operating dashboards',
            '32% faster service response in a recent program',
          ],
        ),
      ],
      'quarterly-report' => const [
        (
          title: 'Q3 business review',
          bullets: ['Performance, learnings, and priorities', 'October 2026'],
        ),
        (
          title: 'Performance snapshot',
          bullets: [
            'Activation increased from 61% to 68%',
            'Revenue grew 12% quarter over quarter',
            'Response time remains the key constraint',
          ],
        ),
        (
          title: 'Priorities for Q4',
          bullets: [
            'Automate setup reminders',
            'Standardize customer handoffs',
            'Review activation cohorts weekly',
          ],
        ),
      ],
      'pitch-deck' => const [
        (
          title: 'The next big idea',
          bullets: [
            'A simpler way to turn customer intent into action',
            'Northstar Labs  |  2026',
          ],
        ),
        (
          title: 'Market and solution',
          bullets: [
            'Teams lose momentum in the first week',
            'Our guided workflow makes the next step obvious',
            'Built for measurable activation',
          ],
        ),
        (
          title: 'Traction and ask',
          bullets: [
            '68% activation in the pilot cohort',
            'Three design partners ready to expand',
            'Seeking \$250,000 to scale delivery',
          ],
        ),
      ],
      _ => throw ArgumentError.value(id, 'id', 'Unknown PPTX template'),
    };
    return _pptx(slides);
  }

  static Uint8List _docx({
    required String title,
    required List<String> blocks,
  }) {
    final body = StringBuffer()..writeAll(blocks);
    body.write(
      '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1080" w:right="1080" w:bottom="1080" w:left="1080"/></w:sectPr>',
    );
    return _zip({
      '[Content_Types].xml': utf8.encode(_docxContentTypes()),
      '_rels/.rels': utf8.encode(
        _rootRelationships(
          'word/document.xml',
          'http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument',
        ),
      ),
      'word/document.xml': utf8.encode(
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>$body</w:body></w:document>',
      ),
      'word/styles.xml': utf8.encode(_docxStyles()),
      'word/numbering.xml': utf8.encode(_docxNumbering()),
      'word/settings.xml': utf8.encode(
        '<w:settings xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:zoom w:percent="100"/></w:settings>',
      ),
      'word/_rels/document.xml.rels': utf8.encode(
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings" Target="settings.xml"/><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/></Relationships>',
      ),
      'docProps/core.xml': utf8.encode(
        '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>${_xml(title)}</dc:title><dc:creator>DocumentApp</dc:creator></cp:coreProperties>',
      ),
      'docProps/app.xml': utf8.encode(
        '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"><Application>DocumentApp</Application></Properties>',
      ),
    });
  }

  static Uint8List _xlsx({
    required String sheetName,
    required List<_XlsxRow> rows,
  }) {
    final rowXml = StringBuffer();
    var maxColumns = 1;
    for (var row = 0; row < rows.length; row++) {
      final cells = rows[row].cells;
      maxColumns = cells.length > maxColumns ? cells.length : maxColumns;
      rowXml.write('<row r="${row + 1}">');
      for (var column = 0; column < cells.length; column++) {
        final cell = cells[column];
        if (cell.value.isEmpty && cell.formula == null) continue;
        final address = '${_columnName(column)}${row + 1}';
        final style = ' s="${cell.style}"';
        if (cell.formula != null) {
          rowXml.write(
            '<c r="$address"$style><f>${_xml(cell.formula!)}</f><v>${_xml(cell.value)}</v></c>',
          );
        } else if (double.tryParse(cell.value) != null) {
          rowXml.write('<c r="$address"$style><v>${_xml(cell.value)}</v></c>');
        } else {
          rowXml.write(
            '<c r="$address" t="inlineStr"$style><is><t>${_xml(cell.value)}</t></is></c>',
          );
        }
      }
      rowXml.write('</row>');
    }
    final lastAddress = rows.isEmpty
        ? 'A1'
        : '${_columnName(maxColumns - 1)}${rows.length}';
    final dimension = rows.isEmpty ? 'A1' : 'A1:$lastAddress';
    final pane = rows.isEmpty
        ? ''
        : '<pane ySplit="2" topLeftCell="A3" state="frozen"/>';
    final filter = rows.length < 2 ? '' : '<autoFilter ref="A2:$lastAddress"/>';
    return _zip({
      '[Content_Types].xml': utf8.encode(_xlsxContentTypes()),
      '_rels/.rels': utf8.encode(
        _rootRelationships(
          'xl/workbook.xml',
          'http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument',
        ),
      ),
      'xl/workbook.xml': utf8.encode(
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="${_xml(sheetName)}" sheetId="1" r:id="rId1"/></sheets></workbook>',
      ),
      'xl/_rels/workbook.xml.rels': utf8.encode(
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>',
      ),
      'xl/styles.xml': utf8.encode(_xlsxStyles()),
      'xl/worksheets/sheet1.xml': utf8.encode(
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><dimension ref="$dimension"/><sheetViews><sheetView workbookViewId="0">$pane</sheetView></sheetViews><cols><col min="1" max="$maxColumns" width="18" customWidth="1"/></cols><sheetData>$rowXml</sheetData>$filter</worksheet>',
      ),
    });
  }

  static Uint8List _pptx(List<({String title, List<String> bullets})> slides) {
    final slideEntries = <String, List<int>>{};
    final slideRelationships = <String, List<int>>{};
    final presentationRelationships = StringBuffer(
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>',
    );
    final slideIds = StringBuffer();
    for (var index = 0; index < slides.length; index++) {
      final number = index + 1;
      final slideName = 'ppt/slides/slide$number.xml';
      final relName = 'ppt/slides/_rels/slide$number.xml.rels';
      slideEntries[slideName] = utf8.encode(
        _slideXml(slides[index].title, slides[index].bullets),
      );
      slideRelationships[relName] = utf8.encode(
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/></Relationships>',
      );
      presentationRelationships.write(
        '<Relationship Id="rId${index + 2}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide$number.xml"/>',
      );
      slideIds.write('<p:sldId id="${256 + index}" r:id="rId${index + 2}"/>');
    }
    presentationRelationships.write('</Relationships>');
    final parts = <String, List<int>>{
      '[Content_Types].xml': utf8.encode(_pptxContentTypes(slides.length)),
      '_rels/.rels': utf8.encode(
        _rootRelationships(
          'ppt/presentation.xml',
          'http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument',
        ),
      ),
      'ppt/presentation.xml': utf8.encode(
        '<p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst><p:sldIdLst>$slideIds</p:sldIdLst><p:sldSz cx="12192000" cy="6858000" type="screen16x9"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>',
      ),
      'ppt/_rels/presentation.xml.rels': utf8.encode(
        presentationRelationships.toString(),
      ),
      'ppt/slideMasters/slideMaster1.xml': utf8.encode(_slideMasterXml()),
      'ppt/slideMasters/_rels/slideMaster1.xml.rels': utf8.encode(
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/></Relationships>',
      ),
      'ppt/slideLayouts/slideLayout1.xml': utf8.encode(_slideLayoutXml()),
      'ppt/slideLayouts/_rels/slideLayout1.xml.rels': utf8.encode(
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/></Relationships>',
      ),
      'ppt/theme/theme1.xml': utf8.encode(_themeXml()),
    };
    parts.addAll(slideEntries);
    parts.addAll(slideRelationships);
    return _zip(parts);
  }

  static String _slideXml(String title, List<String> bullets) {
    final body = StringBuffer();
    for (final bullet in bullets) {
      body.write(
        '<a:p><a:pPr marL="342900" indent="-171450"><a:buChar char="•"/></a:pPr><a:r><a:rPr lang="en-US" sz="1800"/><a:t>${_xml(bullet)}</a:t></a:r><a:endParaRPr lang="en-US"/></a:p>',
      );
    }
    return '<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/><p:sp><p:nvSpPr><p:cNvPr id="2" name="Title"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="685800" y="457200"/><a:ext cx="10972800" cy="914400"/></a:xfrm></p:spPr><p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:rPr lang="en-US" sz="2800" b="1"/><a:t>${_xml(title)}</a:t></a:r><a:endParaRPr lang="en-US"/></a:p></p:txBody></p:sp><p:sp><p:nvSpPr><p:cNvPr id="3" name="Body"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="914400" y="1600200"/><a:ext cx="10668000" cy="4114800"/></a:xfrm></p:spPr><p:txBody><a:bodyPr/><a:lstStyle/>$body</p:txBody></p:sp></p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>';
  }

  static String _slideMasterXml() =>
      '<p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:cSld name="Master"><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld><p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/><p:sldLayoutIdLst><p:sldLayoutId id="1" r:id="rId1"/></p:sldLayoutIdLst><p:txStyles><p:titleStyle/><p:bodyStyle/><p:otherStyle/></p:txStyles></p:sldMaster>';

  static String _slideLayoutXml() =>
      '<p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="blank"><p:cSld name="Blank"><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>';

  static String _themeXml() =>
      '<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="DocumentApp"><a:themeElements><a:clrScheme name="DocumentApp"><a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1><a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1><a:dk2><a:srgbClr val="1F2937"/></a:dk2><a:lt2><a:srgbClr val="F8FAFC"/></a:lt2><a:accent1><a:srgbClr val="2563EB"/></a:accent1><a:accent2><a:srgbClr val="0F766E"/></a:accent2><a:accent3><a:srgbClr val="D97706"/></a:accent3><a:accent4><a:srgbClr val="7C3AED"/></a:accent4><a:accent5><a:srgbClr val="DB2777"/></a:accent5><a:accent6><a:srgbClr val="0891B2"/></a:accent6><a:hlink><a:srgbClr val="0563C1"/></a:hlink><a:folHlink><a:srgbClr val="954F72"/></a:folHlink></a:clrScheme><a:fontScheme name="DocumentApp"><a:majorFont><a:latin typeface="Aptos Display"/></a:majorFont><a:minorFont><a:latin typeface="Aptos"/></a:minorFont></a:fontScheme><a:fmtScheme name="DocumentApp"><a:fillStyleLst/><a:lnStyleLst/><a:effectStyleLst/><a:bgFillStyleLst/></a:fmtScheme></a:themeElements></a:theme>';

  static String _docxStyles() =>
      '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Aptos" w:hAnsi="Aptos"/><w:sz w:val="22"/><w:color w:val="1F2937"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="160" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults><w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Normal"/><w: pPr><w:jc w:val="center"/><w:spacing w:after="240"/></w: pPr><w:rPr><w:b/><w:sz w:val="36"/><w:color w:val="1D4ED8"/></w:rPr></w:style><w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="260" w:after="100"/></w:pPr><w:rPr><w:b/><w:sz w:val="26"/><w:color w:val="0F766E"/></w:rPr></w:style><w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="heading 2"/><w:basedOn w:val="Normal"/><w:pPr><w:spacing w:before="180" w:after="80"/></w:pPr><w:rPr><w:b/><w:sz w:val="23"/><w:color w:val="1D4ED8"/></w:rPr></w:style><w:style w:type="paragraph" w:styleId="ListBullet"><w:name w:val="List Bullet"/><w:basedOn w:val="Normal"/><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr></w:style><w:style w:type="table" w:styleId="TableGrid"><w:name w:val="Table Grid"/></w:style></w:styles>'
          .replaceAll('<w: pPr>', '<w:pPr>')
          .replaceAll('</w: pPr>', '</w:pPr>');

  static String _docxContentTypes() =>
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/><Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/><Override PartName="/word/settings.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/><Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/><Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/></Types>';

  static String _docxNumbering() =>
      '<w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:abstractNum w:abstractNumId="0"><w:multiLevelType w:val="singleLevel"/><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="bullet"/><w:lvlText w:val="•"/><w:lvlJc w:val="left"/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr><w:rPr><w:rFonts w:ascii="Symbol" w:hAnsi="Symbol"/></w:rPr></w:lvl></w:abstractNum><w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num></w:numbering>';

  static String _xlsxContentTypes() =>
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/></Types>';

  static String _pptxContentTypes(int count) =>
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/><Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/><Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/><Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>${List<String>.generate(count, (index) => '<Override PartName="/ppt/slides/slide${index + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>').join()}</Types>';

  static String _rootRelationships(String target, String type) =>
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="$type" Target="$target"/></Relationships>';

  static String _paragraph(
    String text, {
    String? style,
    bool bold = false,
    String? align,
  }) {
    final properties = StringBuffer();
    if (style != null) properties.write('<w:pStyle w:val="$style"/>');
    if (align != null) properties.write('<w:jc w:val="$align"/>');
    final runProperties = bold ? '<w:rPr><w:b/></w:rPr>' : '';
    return '<w:p><w:pPr>$properties</w:pPr><w:r>$runProperties<w:t xml:space="preserve">${_xml(text)}</w:t></w:r></w:p>';
  }

  static String _bullet(String text) =>
      '<w:p><w:pPr><w:pStyle w:val="ListBullet"/></w:pPr><w:r><w:t>${_xml(text)}</w:t></w:r></w:p>';

  static String _table(List<String> headers, List<List<String>> rows) {
    final output = StringBuffer(
      '<w:tbl><w:tblPr><w:tblStyle w:val="TableGrid"/><w:tblW w:w="0" w:type="auto"/></w:tblPr>',
    );
    void writeRow(List<String> values, {bool header = false}) {
      output.write('<w:tr>');
      for (final value in values) {
        output.write(
          '<w:tc><w:tcPr><w:tcW w:w="2200" w:type="dxa"/></w:tcPr><w:p><w:r>${header ? '<w:rPr><w:b/><w:color w:val="FFFFFF"/></w:rPr>' : ''}<w:t>${_xml(value)}</w:t></w:r></w:p></w:tc>',
        );
      }
      output.write('</w:tr>');
    }

    writeRow(headers, header: true);
    for (final row in rows) {
      writeRow(row);
    }
    output.write('</w:tbl>');
    return output.toString();
  }

  static String _xlsxStyles() =>
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><numFmts count="1"><numFmt numFmtId="164" formatCode="&quot;\$&quot;#,##0.00;[Red](&quot;\$&quot;#,##0.00);-"/></numFmts><fonts count="2"><font><sz val="11"/><name val="Aptos"/><color rgb="FF1F2937"/></font><font><b/><sz val="11"/><name val="Aptos Display"/><color rgb="FFFFFFFF"/></font></fonts><fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FF2563EB"/><bgColor indexed="64"/></patternFill></fill></fills><borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellXfs count="4"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/><xf numFmtId="0" fontId="1" fillId="2" borderId="0" applyFont="1" applyFill="1"/><xf numFmtId="164" fontId="0" fillId="0" borderId="0" applyNumberFormat="1"/><xf numFmtId="10" fontId="0" fillId="0" borderId="0" applyNumberFormat="1"/></cellXfs></styleSheet>';

  static String _xml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static Uint8List _zip(Map<String, List<int>> parts) {
    final archive = Archive();
    for (final entry in parts.entries) {
      archive.addFile(ArchiveFile.bytes(entry.key, entry.value));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static String _columnName(int index) {
    var value = index + 1;
    final result = StringBuffer();
    while (value > 0) {
      final remainder = (value - 1) % 26;
      result.writeCharCode(65 + remainder);
      value = (value - 1) ~/ 26;
    }
    return result.toString().split('').reversed.join();
  }
}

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
