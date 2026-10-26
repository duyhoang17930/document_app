# DocumentApp — Home Recent Tools, Document Preview và Settings

## Phạm vi

Task này chỉ sửa Recent Tools ở Home, preview/thumbnail của Recent Documents, preference hiển thị preview và các test liên quan. Không thay đổi document engine, conversion engine, scanner/OCR, Global Background, Liquid Glass hoặc bottom navigation.

## 1. Recent Tools

### Root cause

`HomePage` đã lắng nghe `LocalDocumentLibrary`, nhưng `recordToolUse()` chỉ ghi recent-tools file và không phát `ChangeNotifier`. Vì vậy Home đang mounted trong shell/indexed stack không biết history đã thay đổi. Một số luồng cũng ghi history background nên việc reload thủ công không đáng tin cậy.

### Cách sửa

- `LocalDocumentLibrary.recordToolUse()` gọi `notifyListeners()` chỉ sau khi ghi history thành công.
- Home tiếp tục dùng listener hiện có và `_loadRecent()`; không thêm polling hoặc event bus.
- Lịch sử vẫn dùng file local hiện tại, không đổi storage.
- Các entry point ghi MRU sau khi lệnh `context.push` được gọi thành công; lỗi route đồng bộ đi qua `catch` và không tạo history giả.
- Logic MRU hiện có được giữ nguyên: action mới lên đầu, action trùng bị loại khỏi vị trí cũ, giới hạn 8 item được giữ.

### Spacing/order

`_HomeRecentTools` trước đây dùng `MainAxisAlignment.spaceBetween`, khiến chỉ 2 tool bị đẩy ra hai mép. Layout mới:

- Dùng danh sách tool thực tế sau khi resolve từ registry.
- Dồn item từ trái sang phải với khoảng cách cố định 4px.
- Không tạo placeholder.
- Tự giảm số item nhìn thấy trên màn hình quá hẹp để không overflow; View all vẫn mở toàn bộ Tools.
- Giữ nguyên icon, label, card và thao tác mở tool.

## 2. Document preview

### Root cause alignment

Row Home dùng khung `36×46`, nhưng `_FileThumbnail` compact trước đây dựng nội dung `35×52`. Container có clip nên thumbnail bị cắt/lệch theo chiều dọc. Preview ảnh còn dùng `BoxFit.cover`, có thể crop ảnh ngang/dọc.

### Cách sửa

- Thumbnail list compact dùng khung cao 46px và được căn giữa trong parent.
- Preview dùng `BoxFit.contain`, không stretch/crop ảnh bất thường.
- Image, PDF và Office preview dùng cùng `DocumentThumbnailService`.
- Image preview được decode bounded tối đa 288px cạnh dài rồi encode lại PNG preview; không giữ bitmap full-resolution trong widget.
- `Image.memory` vẫn có cache bounds 288px.

### Format hỗ trợ

- **PDF:** render trang đầu bằng `pdfrx`, chiều rộng giới hạn 288px.
- **Image:** đọc ảnh thật, bounded preview, cache theo metadata file.
- **DOCX/XLSX/PPTX:** dùng embedded OOXML thumbnail nếu có; nếu không có thì tạo content excerpt bounded từ trang/slide/sheet đầu. App không thêm converter PDF nặng chỉ cho Home.
- **Unsupported/corrupt/locked:** fallback icon hiện có.

Cache preview là in-memory, tối đa 64 entry, các job được serialize. Cache key gồm path, size và modified timestamp; file thay đổi sẽ tạo key mới. Cache không ghi đè file gốc, không đưa ảnh lên public gallery/network và không log nội dung tài liệu.

## 3. Settings preference

Preference cũ `showThumbnails` được tái sử dụng để tránh migration không cần thiết:

- `true` = **First-page preview** — mặc định fresh install.
- `false` = **File thumbnail / icon**.

Settings hiện có row **Document preview style** và bottom sheet chọn hai option. Provider Riverpod cập nhật ngay nên Home đổi chế độ ngay, không reload app. Preference vẫn lưu qua `SecureSettingsRepository`; dữ liệu cũ có giá trị `false` vẫn được tôn trọng. Chỉ dữ liệu chưa từng lưu mới nhận default `true`.

## 4. Files đã sửa

- `lib/src/services/local_document_library.dart` — notification sau khi ghi tool history.
- `lib/src/screens/tools_page.dart`, `lib/src/navigation/app_shell.dart` — gọi navigation trước khi ghi MRU để route lỗi đồng bộ không tạo history giả.
- `lib/src/screens/home_recent_widgets.dart` — MRU layout compact/responsive.
- `lib/src/screens/home_document_widgets.dart` — căn giữa khung thumbnail list.
- `lib/src/screens/app_page_widgets.dart` — kích thước/fit/cache preview dùng chung.
- `lib/src/services/document_thumbnail_service.dart` — bounded image preview và cache path metadata.
- `lib/src/app.dart` — default preview first-page.
- `lib/features/settings/src/settings_repository.dart` — default/fallback persistence mới.
- `lib/src/screens/settings_page.dart` — picker Document preview style.
- `lib/l10n/app_en.arb`, `lib/l10n/app_vi.arb` và generated localization files.
- `test/services/local_document_library_notifications_test.dart` — kiểm tra notification Recent Tools.
- `test/feature_settings/settings_repository_test.dart`, `test/checklist/10_settings/settings_test.dart` — kiểm tra default mới và persisted icon mode.

## 5. Verification

- `dart format`: pass.
- `flutter analyze --no-pub`: **pass — No issues found**.
- Focused tests: **19 passed** gồm Settings repository, Settings checklist, Home checklist và library notification.
- `git diff --check`: pass; chỉ còn warning line-ending Git hiện có trên một test file.
- Android emulator runtime: **đã chạy** `emulator-5554`, Android 17/API 37, 1080×2400.
  - Home hiển thị Recent Tools dồn đều từ trái sang phải.
  - PNG `print-ui-e2e-final-repeat.png` hiển thị preview ảnh thật, căn trong khung và không méo.
  - Settings hiển thị picker `Document preview style` với hai option.
  - Chuyển sang `File thumbnail / icon` cập nhật Home ngay khi quay lại.

Runtime log có skipped frames trong startup/WebView warm-up; đây là workload khởi động hiện có, không dùng để kết luận FPS của preview. Chưa chạy Profile benchmark riêng cho preview.

## 6. Giới hạn

DOCX/XLSX/PPTX chưa được rasterize thành bản render trang hoàn chỉnh trong Home vì engine hiện tại không có renderer first-page nhẹ, độc lập và an toàn để dùng cho thumbnail. App dùng embedded thumbnail/content excerpt hoặc icon fallback thay vì chạy conversion mới mỗi lần Home build.
