# Task 05.1 — Storage Safety & Data Loss Prevention

**Ngày:** 2026-10-27 (Asia/Bangkok)  
**Phạm vi:** FA-01 path traversal/sandbox escape và FA-02 concurrent rename/data loss.  
**Kết luận:** **PARTIAL — hai lỗi tái hiện được đã được sửa và kiểm tra trên Windows host, Android emulator và nhiều FileService/isolate hợp tác. Chưa xác minh iOS/macOS, tiến trình native riêng, hoặc crash/power-loss giữa lúc cập nhật binary và metadata.**

## Tóm tắt

- FA-01: các path traversal, đường dẫn thoát root, sibling-prefix, drive/UNC injection và symlink escape trong các trường hợp đã kiểm tra đều bị từ chối trước khi thao tác file. Sentinel ngoài sandbox giữ nguyên bytes.
- FA-02: các rename hợp tác tới cùng một tên được tuần tự hóa theo sandbox. Một thao tác thắng; thao tác còn lại nhận collision rõ ràng; source của thao tác thua vẫn còn nguyên. Đã kiểm tra giữa nhiều service instance và Dart isolate.
- Import, save, Save As, delete, recovery, mở/đọc tài liệu, thumbnail và tool input/output được nối với cùng sandbox validation/coordination ở các caller liên quan.
- Recovery sidecar của XLSX/PPTX/PDF và DOCX startup recovery cũng được rà soát: thao tác ghi/xóa/khôi phục giờ chạy trên path đã validate dưới directory lock.
- Không đổi document-engine source, schema database, UI layout hoặc chức năng ngoài luồng lưu trữ liên quan.
- Còn residual risk: `dart:io` không cung cấp thao tác mở/rename theo directory handle với `O_NOFOLLOW`/no-replace thống nhất. Kiểm tra path rồi thao tác có thể bị một actor bên ngoài, không dùng lock của app, đua thay symlink. OS lock là advisory; không ngăn external writer cố tình bỏ qua cơ chế này.

## Nền và reproduction trước sửa

Audit tại revision `73d99477e1cbe44b9b3fa162506db69192b55809` ghi nhận:

- FA-01: traversal đọc được sentinel `[1, 2, 3]`, ghi đè thành `[9]` và xóa được file ngoài root (`deleted: true`).
- FA-02: hai rename đồng thời cùng trả thành công, nhưng chỉ còn một file đích; audit ghi `rename [FileItem, FileItem] remaining=1`.

Các giá trị này lấy từ `docs/reports/artifacts/full_application_audit/adversarial_windows_events.jsonl`. Chúng là reproduction của audit trước sửa, không phải kết quả đo lại code mới.

## FA-01 — Path validation và sandbox containment

### Hợp đồng path

`SandboxLocation` lưu **absolute path**. `SandboxFileService` diễn giải path bằng `package:path` với style của nền tảng hiện tại. Path được chấp nhận khi là strict child của root đã chuẩn hóa/canonicalize; bản thân root không phải một document. Đây là hợp đồng hiện hữu được giữ, không chuyển sang diễn giải âm thầm relative path.

### Hành vi sau sửa

`_fileFor`:

1. Từ chối location không phải `SandboxLocation`, path không absolute, mọi segment `..`, và backslash trên POSIX theo policy rõ ràng.
2. Chuẩn hóa lexical path và so với root lexical/canonical bằng phép relative path theo segment; không dùng `startsWith(rootPrefix)`.
3. Duyệt từng segment. Từ chối symlink, resolve các segment đã tồn tại và xác nhận vẫn nằm trong canonical root. Segment đích chưa tồn tại chỉ được giữ sau một parent đã được xác nhận.
4. Từ chối root và tên lock file dành riêng.

Các read/write/delete/rename đi qua resolver trước thao tác; write còn yêu cầu source tồn tại để một editor giữ `FileItem` cũ không thể tạo lại path đã rename. Import tạo tên duy nhất trong lock và tính cả tên `.tmp`/`.bak` để tránh chiếm staging artifact đang dùng.

Recovery sidecar không được nối trực tiếp từ `FileItem.location.path` nữa. `writeSiblingArtifact` yêu cầu source hợp lệ; `deleteSiblingArtifacts` kiểm tra suffix, không follow symlink và cho phép dọn artifact an toàn khi primary source đã bị rename/xóa. Các suffix recovery được cố định tại caller.

### Bằng chứng kiểm thử

- Windows host `test/core/file_safety_test.dart`: nested path hợp lệ pass; traversal cho read/write/delete/rename, sibling-prefix, root target, drive/UNC và separator variants bị từ chối; sentinel giữ nguyên bytes.
- Android emulator integration: traversal và symlink parent/file tới sentinel bên ngoài bị từ chối; sentinel vẫn `[21, 22, 23]`.
- Test tạo symlink bị skip trên Windows host do điều kiện quyền/khả năng tạo symlink của môi trường; nhánh symlink được chạy trên Android emulator.

### Giới hạn bảo mật còn lại

Resolver từ chối symlink tồn tại khi kiểm tra, nhưng Dart `dart:io` không cho thực hiện toàn bộ resolve + open/delete/rename nguyên tử tương đối với directory handle. Vì vậy vẫn còn TOCTOU nếu một actor có quyền ghi trực tiếp vào sandbox thay symlink đúng giữa kiểm tra và thao tác. Các thao tác DocumentApp hợp tác được tuần tự hóa; actor ngoài app không bị ngăn bằng API này. Không tuyên bố loại bỏ hoàn toàn sandbox escape trong threat model có actor filesystem chủ động.

## FA-02 — Rename đồng thời và nhất quán metadata

### Phối hợp thao tác

`AtomicFileWriter.withDirectoryLock` kết hợp:

- mutex trong isolate để xếp hàng các Future cùng directory;
- file lock ổn định `.documentapp-operation.lock` (file rỗng, giữ nguyên để các handle cùng khóa một đối tượng OS) với `RandomAccessFile.lock(FileLock.blockingExclusive)`;
- khóa theo path, sắp thứ tự để tránh deadlock khi rename có source và destination.

Lock có phạm vi sandbox, nên các instance `SandboxFileService` cùng root và các isolate cùng khóa file ổn định. Lock file không bị xóa khi nhả khóa. Nó là advisory coordination cho các caller dùng chung protocol, không phải khóa chống mọi chương trình khác trên filesystem.

Rename kiểm tra source/destination trong lock, không ghi đè destination, và trả `FormatException` nếu tên đã tồn tại. Khi caller truyền callback repository, binary rename và metadata commit chạy trong directory lock. Nếu callback ném lỗi, service thử rename binary về source trước khi trả lỗi gốc; nếu rollback cũng lỗi thì trả lỗi filesystem nêu rõ rollback thất bại.

### Bằng chứng kiểm thử

- Hai và ba service instance cạnh tranh cùng destination: đúng một winner, các source còn đủ và bytes đúng; lặp nhiều lượt.
- Trên Windows, rename `Target.pdf` rồi thử `target.PDF` bị từ chối như collision; bytes của cả winner và source còn lại giữ nguyên.
- Cross-isolate rename dùng chung OS lock file pass.
- Rename vs import/save/delete, stale save sau rename, lỗi commit metadata rồi rollback, retry sau collision và operation đang chạy được kiểm tra trong focused suite.
- Android Profile integration kiểm tra hai `SandboxFileService` cùng sandbox, repository chỉ ghi winner, source của loser vẫn đọc được và stale save bị từ chối.

### Giới hạn nhất quán

Filesystem rename và Drift metadata không nằm trong một transaction ACID chung. Lỗi repository được rollback khi còn chạy và callback ném lỗi; kill process/power loss đúng giữa hai bước chưa được inject. Rollback cũng có thể thất bại do lỗi filesystem hoặc actor ngoài app thay đổi destination. Không tuyên bố bảo đảm crash-atomic xuyên filesystem/database.

## Tích hợp và regression liên quan

- `LocalDocumentLibrary`/repository giữ cơ chế notification hiện có; callback repository được đưa vào thao tác rename đã khóa. Recent/Home refresh được kiểm tra trong regression widget/service suite.
- Save/Save As và editor open/read kiểm tra lại nguồn qua `SandboxFileService`; stale source không được tái tạo. Thumbnail và các thao tác file Home dùng safe read.
- Autosave/discard recovery của spreadsheet/presentation/PDF dùng `writeSiblingArtifact`/`deleteSiblingArtifacts`. DOCX startup recovery gọi `DocxFileStore` bên trong `withValidatedFilePath`, nên giữ nguyên kiểm tra định dạng/recovery của engine nhưng path và lock do FileService quản lý.
- Offline document tools nhận service sandbox có thể inject cho test và dùng safe reads/writes cho file nằm trong app library. File pickers, scanner staging và system-temp outputs vẫn có ownership/path riêng theo luồng hiện hữu; không bị chuyển thành sandbox library tùy tiện.
- Atomic write/recovery giữ staging `.tmp`/`.bak`, validation, rollback và recovery. Symlink ở target/artifact bị từ chối.
- Một deadlock trong Word save được phát hiện khi bọc UI save bên ngoài autosave coordinator: callback queued ở Zone khác tự đợi directory lock của chính thao tác đang chờ. Bọc thừa đã bỏ; kiểm tra tồn tại và khóa được đặt tại điểm commit FileService. Word workspace/save/print focused tests pass sau sửa.
- Thay đổi test của các luồng DOCX/XLSX/PPTX/PDF chủ yếu inject sandbox temp roots hoặc đồng bộ fixture với FileService mới; không thay engine implementation.

## Kết quả xác minh

| Kiểm tra | Kết quả |
|---|---|
| `flutter test --no-pub test/core/file_safety_test.dart` trên Windows | **16 passed, 1 skipped, 0 failed** |
| Storage timing probe (Windows, 25 lần, payload 4 KiB) | median read **4,102 µs**, write **11,787 µs**, rename **8,323 µs**, two-service contention **14,844 µs**; lock file **0 bytes** |
| RSS endpoint delta trong probe | **+1,806,336 bytes**; số đo endpoint chịu ảnh hưởng GC/harness, không phải peak hay overhead quy kết riêng cho lock |
| File safety + library recovery sau sửa sidecar | **20 passed, 1 skipped, 0 failed** |
| Excel/PowerPoint/PDF editor workflow sau sửa sidecar | **15 passed, 0 failed** |
| Android Profile `storage_safety_android_test.dart` trên `emulator-5554`, chạy lại sau sửa cuối | **Pass**; gồm traversal, symlink parent/file, concurrent rename và repository/source integrity |
| Focused cross-operation host suite trước phần sửa sidecar cuối | **117 passed, 2 skipped, 0 failed**; gồm atomic/recovery, repository/library, tools và editor/save workflows |
| `flutter analyze --no-pub` | **No issues found** |
| `dart format` file Task 05.1 | **Pass** |
| `git diff --check` | **Pass**; chỉ có thông báo Git về chuyển LF/CRLF trên một số file, không có whitespace error |
| `lib/engines/**` source | Không có file bị sửa |

Latency là một phép đo host trong test harness, không có baseline trước sửa nên không dùng để tuyên bố nhanh hơn/chậm hơn. RSS không phải peak memory. Emulator chạy Android 17/API 37; cold startup có skipped frames trong log nhưng integration assertions pass, không dùng log đó làm benchmark hiệu năng.

Full repository test suite không được chạy trong task này. Hai skip trong focused cross-operation suite được giữ nguyên; không đổi skip để làm xanh. Trên Windows symlink host case cũng được skip như nêu trên, nhưng symlink escape có Android runtime coverage.

## File thay đổi

### Storage core và dependency

- `lib/core/src/files/file_service.dart` — path contract/containment, symlink policy, directory coordination cho import/read/write/delete/rename, no-overwrite và repository rollback.
- `lib/core/src/files/atomic_file_writer.dart` — directory OS lock, per-path coordination, safe reads/writes/recovery và `requireExisting`.
- `pubspec.yaml`, `pubspec.lock` — khai báo `path` trực tiếp; phiên bản đã có trong dependency graph không đổi, không thêm package mới.

### Tích hợp trực tiếp

- `lib/src/screens/document_editor_loading.dart`
- `lib/src/screens/document_editor_menu.dart`
- `lib/src/screens/document_editor_navigation.dart`
- `lib/src/screens/document_editor_page.dart`
- `lib/src/screens/document_editor_word_open.dart`
- `lib/src/screens/document_editor_word_output_actions.dart`
- `lib/src/screens/document_editor_word_save.dart`
- `lib/src/screens/file_actions.dart`
- `lib/src/screens/home_page.dart`
- `lib/src/screens/non_word_document_editor_page.dart`
- `lib/src/screens/word_editor_persistence.dart`
- `lib/src/screens/word_editor_session.dart`
- `lib/src/services/document_thumbnail_service.dart`
- `lib/src/services/local_document_library.dart`
- `lib/src/services/offline_document_tool_service.dart`
- `lib/src/screens/non_word_document_editor_page.dart` — autosave/discard sidecar qua sandbox service.

### Test/fixture changes

- Thêm `test/core/file_safety_test.dart` và `integration_test/storage_safety_android_test.dart`.
- Thêm regression cho recovery sidecar ngoài root và cleanup khi primary source không còn.
- Các test file đã cập nhật: `integration_test/docx_open_android_test.dart`, `integration_test/images_to_pdf_android_test.dart`, `integration_test/pdf_to_image_android_test.dart`, `integration_test/word_print_e2e_android_test.dart`, `test/engine_docx/docx_file_store_test.dart`, `test/engine_docx/word_autosave_ui_test.dart`, `test/engine_docx/word_drawing_ui_test.dart`, `test/engine_docx/word_media_ui_test.dart`, `test/engine_docx/word_output_ui_test.dart`, `test/engine_docx/word_persistence_ui_test.dart`, `test/engine_docx/word_save_flow_test.dart`, `test/engine_save_flow_test.dart`, `test/engine_xlsx/spreadsheet_feature_test.dart`, `test/office_pdf_test.dart`, `test/services/images_to_pdf_quality_test.dart`, `test/services/offline_document_tool_service_test.dart`, `test/services/report_regressions_test.dart`, `test/services/tool_hub_service_test.dart`, `test/widgets/excel_workflow_test.dart`, `test/widgets/presentation_workflow_test.dart`, `test/widgets/word_editor_ui_test.dart`, `test/widgets/word_page_break_test.dart`, `test/widgets/word_review_flow_test.dart`, `test/widgets/word_selection_toolbar_test.dart`, `test/word_pdf/word_pdf_ui_test.dart`, `test/word_ui/word_workspace_test.dart`.
- Các fixture thay đổi chủ yếu inject app-owned temporary sandbox roots vào test; không thay đổi expected output để che lỗi dữ liệu.
- Không sửa source trong `lib/engines/` và không đổi database schema.

## Nền tảng chưa xác minh và trạng thái hoàn tất

- **Windows:** host tests và các biến thể path/rename chạy trên Windows. Host không chạy symlink test do khả năng/quyền tạo symlink bị giới hạn.
- **Android:** Profile integration chạy trên emulator, gồm symlink escape và nhiều service instance. Chưa chạy thiết bị vật lý.
- **iOS/macOS:** BLOCKED — môi trường hiện tại là Windows, không có runtime/build host Apple.
- **Tiến trình OS riêng:** chưa có test harness khởi chạy hai process native cùng sandbox. Cross-isolate và cross-instance đã pass; OS advisory lock được dùng, nhưng multi-process behavior chưa được đo trực tiếp.
- **Process kill/power loss/disk-full:** chưa inject.
- **External uncooperative writer và symlink race:** không được khóa; residual TOCTOU như mô tả.

Do đó FA-01 và FA-02 đã được sửa cho các trường hợp tái hiện và các actor DocumentApp hợp tác trên Windows/Android, nhưng Task 05.1 được ghi **PARTIAL / NOT FULLY VERIFIED**, không đánh dấu DONE cho mọi platform/threat model. Không thực hiện Task 05.2.
