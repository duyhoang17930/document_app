# TASK 05.5 — Settings Safety, Accessibility & Localization

## Phạm vi

Đã sửa đúng ba finding trong task: FA-03, FA-11 và FA-12. Không thay đổi document engine, lưu trữ tài liệu, cloud provider flow hoặc chữ ký PDF workflow.

## FA-03 — Phục hồi settings an toàn

### Nguyên nhân

`SecureSettingsRepository.load()` ép kiểu JSON trực tiếp bằng `as bool?` / `as String?` và phân giải enum bằng `ThemePreference.values.byName()`. Sai kiểu gây `TypeError`; enum lạ gây exception. `DocumentApp._restoreSettings()` chạy load bất đồng bộ khi khởi động nên dữ liệu preference lỗi có thể phát sinh async error trước khi trạng thái được áp dụng.

### Sửa

- Parse từng trường độc lập: `languageCode` chỉ nhận `en`/`vi`; `theme` chỉ nhận enum đã biết; các tùy chọn boolean chỉ nhận đúng kiểu `bool`.
- Trường thiếu, `null`, sai kiểu hoặc giá trị không hỗ trợ nhận default riêng của trường đó. Trường hợp JSON hỏng hoặc root không phải object nhận snapshot mặc định.
- Bỏ qua key chưa biết để tương thích dữ liệu cũ/mới.
- `load()` không gọi `save()`/`delete()`: bản JSON lỗi không bị ghi lại hoặc xóa khi phục hồi. Lỗi storage khác vẫn không bị một catch-all mới che giấu.
- Giữ nguyên luồng `save()` và các giá trị mặc định hiện có.

### Kết quả

**PASS.** Test bao gồm round-trip, invalid enum, sai kiểu từng trường, `null`/thiếu field, JSON hỏng, root không hợp lệ, giữ lại các preference hợp lệ và xác nhận giá trị thô không bị ghi lại. Test widget khởi chạy `DocumentApp` xác nhận locale/theme/thumbnail được phục hồi đúng khi các trường cùng bản ghi có kiểu lỗi.

## FA-11 — Kích thước vùng nhấn

- Home `View all`: giữ nguyên vùng hiển thị nội dung, tăng vùng tương tác từ **68×18 lên 68×48 logical px**. Điều chỉnh padding/gap nội bộ của thẻ Recent Tools để dành chỗ cho vùng nhấn mà không tăng chiều cao tổng thể của thẻ.
- Trang kết quả tool `Close`: tăng constraints của `IconButton` từ **32×32 lên 48×48 logical px**; icon vẫn giữ kích thước hiển thị cũ và tooltip/semantics đóng vẫn hoạt động.
- Test Home chạy viewport **320×568** với text scale **1.5×**, kiểm tra kích thước, semantic label/action, điều hướng View all sang Tools và không có lỗi layout.
- Test Close ở dark theme kiểm tra kích thước 48×48, semantic tap action và callback đóng.

### Kết quả

**PASS** trên widget tests cho small viewport, text scale lớn, semantics, thao tác chạm và dark theme. Light theme được dùng cho các test còn lại. Chưa chạy kiểm thử thiết bị Android/iOS hoặc TalkBack/VoiceOver.

## FA-12 — Localization

- Chuyển các nhãn thao tác Cloud Files sang `AppLocalizations`: Connect, Disconnect, Parent folder, Refresh, Upload file, Load more và thông báo cloud unavailable.
- Tên thư mục gốc hiển thị dùng key `allFiles` hiện có; tên thư mục do provider trả về vẫn giữ nguyên.
- Chuyển tiêu đề, mô tả, Clear, Cancel và Use signature của signature dialog sang localization.
- Thêm chuỗi tương ứng vào `app_en.arb` và `app_vi.arb`, sau đó chạy `flutter gen-l10n`. English vẫn là locale mặc định.
- Quét lại hai widget: các nhãn UI do ứng dụng sở hữu đã được chuyển; tên provider và dữ liệu tên file/thư mục từ dịch vụ giữ nguyên như dữ liệu người dùng/provider.

### Kết quả

**PASS** cho kiểm tra chuỗi EN/VI, dựng Cloud Files và đổi locale, cùng signature dialog tiếng Việt ở màn 320×568 với text scale 1.6×. Không phát sinh render exception. Tài khoản cloud thật/OAuth không được kiểm tra trong task này.

## Files thay đổi

- `lib/features/settings/src/settings_repository.dart`
- `lib/src/screens/home_recent_widgets.dart`
- `lib/src/screens/tool_success_widgets.dart`
- `lib/src/screens/cloud_files_page.dart`
- `lib/src/widgets/signature_capture_dialog.dart`
- `lib/l10n/app_en.arb`, `lib/l10n/app_vi.arb`
- `lib/src/l10n/app_localizations.dart`, `app_localizations_en.dart`, `app_localizations_vi.dart` (generated)
- `test/feature_settings/settings_repository_test.dart`
- `test/checklist/01_home/home_test.dart`
- `test/widgets/settings_accessibility_localization_test.dart`
- Báo cáo này.

## Verification

| Kiểm tra | Kết quả |
|---|---|
| `flutter gen-l10n` | **PASS** |
| `dart format` trên các file Dart đã sửa | **PASS** |
| Focused settings/home/accessibility/localization/signature tests | **PASS — 24 tests** |
| `flutter analyze --no-pub` | **PASS — No issues found** |
| `git diff --check` | **PASS**; Git in ra cảnh báo LF→CRLF trên một số file khác đã dirty sẵn trong worktree |
| Android integration/device runtime | **NOT TESTED**; các viewport/cỡ chữ được kiểm tra bằng Flutter widget tests |
| Cloud OAuth với tài khoản live; TalkBack/VoiceOver | **NOT TESTED** |

## Hạn chế

Kiểm thử small display và semantics là widget-level, không thay thế kiểm thử accessibility trên thiết bị thật. Cloud action strings được kiểm tra ở cả hai locale và Cloud Files được dựng/đổi locale; luồng OAuth yêu cầu credentials/tài khoản thật nên không chạy ở đây.
