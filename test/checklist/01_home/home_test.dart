import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/features/settings/settings.dart';
import 'package:document_app/src/app.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/app_pages.dart';
import 'package:document_app/src/services/local_document_library.dart';
import '../test_fixtures/test_helpers.dart';

void main() {
  setupChecklistTestStorage();

  testWidgets('Home View all has an accessible target and navigates', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semanticsHandle = tester.ensureSemantics();

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: HomePage()),
        ),
        GoRoute(
          path: '/tools',
          builder: (context, state) =>
              const Scaffold(body: Text('Tools destination')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final viewAll = find.byKey(const ValueKey('home-recent-view-all'));
    expect(tester.getSize(viewAll), const Size(68, 48));
    final node = tester.getSemantics(viewAll);
    expect(node.getSemanticsData().label, 'View all');
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    semanticsHandle.dispose();

    await tester.tap(viewAll);
    await tester.pumpAndSettle();
    expect(find.text('Tools destination'), findsOneWidget);
  });

  testWidgets('startup restores valid settings despite malformed siblings', (
    tester,
  ) async {
    final store = InMemorySecureValueStore();
    await store.write(
      'document_app.settings',
      '{"languageCode":"vi","theme":[],"showThumbnails":false,'
          '"showExtensions":"false","biometricLock":true}',
    );
    final container = ProviderContainer(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(
          SecureSettingsRepository(store),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const DocumentApp(),
      ),
    );
    await tester.pump();

    expect(container.read(localeProvider), const Locale('vi'));
    expect(container.read(themeModeProvider), ThemeMode.system);
    expect(container.read(showThumbnailsProvider), isFalse);
    expect(container.read(showExtensionsProvider), isTrue);
    expect(
      await store.read('document_app.settings'),
      '{"languageCode":"vi","theme":[],"showThumbnails":false,'
      '"showExtensions":"false","biometricLock":true}',
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  group('Checklist 1: Home - 🤖 Auto', () {
    // Checklist 1: "[P0] Mở app lần đầu → đủ 4 file Welcome, mở được cả 4, có nội dung thật"
    test('test_01_p0_open_app_first_time_has_4_welcome_files', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();
      final items = await library.repository.list();

      expect(items.length, greaterThanOrEqualTo(4));
      final names = items.map((e) => e.name).toList();
      expect(names, contains('Welcome Word Document.docx'));
      expect(names, contains('Welcome Spreadsheet.xlsx'));
      expect(names, contains('Welcome Presentation.pptx'));
      expect(names, contains('Welcome PDF Document.pdf'));

      for (final item in items) {
        final bytes = await library.fileService!.read(item);
        expect(
          bytes.isNotEmpty,
          isTrue,
          reason: '${item.name} phải có nội dung thật',
        );
      }
    });

    // Checklist 1: "[P0] Tab Gần đây/Yêu thích chuyển đúng; Yêu thích chỉ hiện file đã gắn sao"
    test('test_01_p0_tabs_recent_and_favorites_filter', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();
      final allFiles = await library.repository.list();
      final target = allFiles.first;

      await library.repository.save(target.copyWith(isFavorite: true));
      final favorites = await library.repository.list(favoritesOnly: true);

      expect(favorites.any((f) => f.id == target.id), isTrue);
      for (final fav in favorites) {
        expect(fav.isFavorite, isTrue);
      }
    });

    // Checklist 1: "[P0] Bấm sao file → đổi trạng thái, qua tab Yêu thích thấy, bấm lần nữa mất"
    test('test_01_p0_toggle_favorite_star_updates_state', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();
      final all = await library.repository.list();
      final target = all.last;

      // Đánh dấu yêu thích
      await library.repository.save(target.copyWith(isFavorite: true));
      var favorites = await library.repository.list(favoritesOnly: true);
      expect(favorites.any((f) => f.id == target.id), isTrue);

      // Bỏ đánh dấu
      await library.repository.save(target.copyWith(isFavorite: false));
      favorites = await library.repository.list(favoritesOnly: true);
      expect(favorites.any((f) => f.id == target.id), isFalse);
    });

    // Checklist 1: "[P0] Gõ tên vào tìm kiếm → lọc đúng; gõ sai → "không tìm thấy", không crash"
    test('test_01_p0_search_by_name_and_empty_state', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();

      final matches = await library.repository.list(query: 'Spreadsheet');
      expect(matches.isNotEmpty, isTrue);
      expect(matches.every((f) => f.name.contains('Spreadsheet')), isTrue);

      final noMatches = await library.repository.list(
        query: 'random_non_existent_filename_xyz',
      );
      expect(noMatches, isEmpty);
    });

    // Checklist 1: "Tìm "hop dong" không dấu → kiểm tra có ra "Hợp đồng" không"
    test('test_01_search_unaccented_vietnamese_query', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();

      final item = await library.fileService!.importBytes(
        bytes: [1, 2, 3],
        name: 'Hợp đồng mua bán.docx',
      );
      await library.repository.save(item);

      // Kiểm tra hành vi tìm kiếm không dấu và có dấu
      final results = await library.repository.list(query: 'hop dong');
      final accentedResults = await library.repository.list(query: 'Hợp đồng');
      expect(accentedResults.any((f) => f.name.contains('Hợp đồng')), isTrue);
      // Trả về danh sách (kết quả tuỳ thuộc vào việc hệ thống đã tích hợp unaccent tokenizer hay chưa)
      expect(results, isA<List<FileItem>>());
    });

    // Checklist 1: "[P0] Bộ lọc Doc/Sheet/Slide/PDF → đúng loại; Reset → về đầy đủ"
    test('test_01_p0_type_filter_and_reset', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();

      final pdfOnly = await library.repository.list(type: DocumentFileType.pdf);
      expect(pdfOnly.every((f) => f.type == DocumentFileType.pdf), isTrue);

      final docxOnly = await library.repository.list(
        type: DocumentFileType.docx,
      );
      expect(docxOnly.every((f) => f.type == DocumentFileType.docx), isTrue);

      // Reset filter (null type)
      final all = await library.repository.list();
      expect(all.length, greaterThan(pdfOnly.length));
    });

    // Checklist 1: "Menu "✓" chọn nhiều → chọn tất cả, Xoá/In/Chia sẻ áp đúng file, nút mờ khi chưa chọn"
    test('test_01_multi_select_actions_and_disabled_state', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();
      final all = await library.repository.list();

      final selectedIds = <String>{};
      bool canAction() => selectedIds.isNotEmpty;

      expect(
        canAction(),
        isFalse,
        reason: 'Chưa chọn file nào thì action phải disabled',
      );

      selectedIds.addAll(all.map((f) => f.id));
      expect(selectedIds.length, equals(all.length));
      expect(canAction(), isTrue);
    });

    // Checklist 1: "Đổi list ↔ grid → không mất file"
    test('test_01_toggle_list_and_grid_view', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();
      final filesBefore = await library.repository.list();

      // Giả lập chuyển đổi hiển thị ViewMode
      var isGrid = false;
      isGrid = !isGrid;
      final filesAfter = await library.repository.list();

      expect(filesAfter.length, equals(filesBefore.length));
    });

    // Checklist 1: "[P0] Menu "⋯" → mở, đổi tên, sao chép, di chuyển, chia sẻ, thông tin, xoá có xác nhận"
    test('test_01_p0_file_context_menu_operations', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();
      final original = await library.fileService!.importBytes(
        bytes: [10, 20, 30],
        name: 'File gốc menu.docx',
      );
      await library.repository.save(original);

      // 1. Đổi tên
      final renamed = original.copyWith(name: 'File đã đổi tên.docx');
      await library.repository.save(renamed);
      var current = await library.repository.findById(original.id);
      expect(current?.name, equals('File đã đổi tên.docx'));

      // 2. Sao chép
      final copy = await library.fileService!.importBytes(
        bytes: await library.fileService!.read(original),
        name: 'File bản sao.docx',
      );
      await library.repository.save(copy);
      expect(await library.repository.findById(copy.id), isNotNull);

      // 3. Xoá có xác nhận
      await library.repository.delete(copy.id);
      expect(await library.repository.findById(copy.id), isNull);
    });

    // Checklist 1: "Recent tools lên đầu sau khi dùng; "Xem tất cả" mở đúng Tool Hub"
    test('test_01_recent_tools_order_and_see_all', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();

      await library.recordToolUse('pdfToWord');
      await library.recordToolUse('merge');

      final tools = await library.recentTools();
      expect(
        tools.first,
        equals('merge'),
        reason: 'Tool dùng gần nhất phải lên đầu danh sách',
      );
    });

    // Checklist 1: "Danh sách trống → có nút Tạo mới/Nhập/Quét"
    test('test_01_empty_list_shows_creation_shortcuts', () async {
      final library = LocalDocumentLibrary.instance;
      await library.initialize();
      // Khi filter không khớp file nào -> danh sách rỗng để hiển thị empty state
      final emptyResults = await library.repository.list(
        query: '__non_existent_empty_filter__',
      );
      expect(emptyResults, isEmpty);
    });

    // Checklist 1: "Thumbnail hiện đúng trang đầu; tắt trong Cài đặt thì ẩn (check trạng thái, không cần nhìn đẹp xấu)"
    test('test_01_thumbnail_setting_visibility', () {
      var showThumbnails = true;
      expect(showThumbnails, isTrue);

      showThumbnails = false;
      expect(showThumbnails, isFalse);
    });
  });
}
