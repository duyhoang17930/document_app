import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// No repository, clock, thumbnails, or platform channels in screenshot fixtures.
class OfficeFixture extends StatelessWidget {
  const OfficeFixture({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListView(
      padding: AppLayout.pagePadding,
      children: [
        AppPageHeader(title: l10n.appName),
        const SizedBox(height: AppSpacing.md),
        TextField(
          decoration: InputDecoration(
            hintText: l10n.search,
            prefixIcon: const Icon(Icons.search),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSectionHeader(title: l10n.recentTools),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final type in DocumentSemanticColor.values)
                    DocumentTypeBadge(type: type),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppSegmentedTabs<bool>(
          choices: [
            AppChoice(false, l10n.recent),
            AppChoice(true, l10n.favorites),
          ],
          selected: false,
          onSelected: (_) {},
        ),
        const SizedBox(height: AppSpacing.sm),
        AppFilterChips<String>(
          choices: const [
            AppChoice('docx', 'DOCX'),
            AppChoice('xlsx', 'XLSX'),
            AppChoice('pptx', 'PPTX'),
            AppChoice('pdf', 'PDF'),
          ],
          selected: const {'docx'},
          onChanged: (_) {},
        ),
        const SizedBox(height: AppSpacing.md),
        AppSurface(
          child: Column(
            children: [
              for (final entry in [
                (DocumentSemanticColor.word, l10n.meetingNotes),
                (DocumentSemanticColor.sheet, l10n.budgetSheet),
                (DocumentSemanticColor.slide, l10n.projectSlides),
              ])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: DocumentTypeBadge(type: entry.$1),
                  title: Text(entry.$2),
                  subtitle: const Text('2026-10-14 · 24 KB'),
                  trailing: const Icon(Icons.star_border),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
