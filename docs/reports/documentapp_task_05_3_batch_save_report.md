# Task 05.3 — Batch Save Retry Safety & Data Consistency

## Kết luận

FA-07 đã được sửa cho các lỗi lưu batch có thể bắt và xử lý trong phiên chạy: batch dùng chính sách all-or-nothing, retry cùng draft không nhân đôi output, và lỗi rollback được báo rõ thay vì trả thành công. Kiểm thử không tìm thấy file mồ côi hoặc record hoạt động dư sau các lỗi repository, filesystem, validation và cancellation đã mô phỏng.

**Không tuyên bố crash-atomic.** File system và Drift không có transaction chung. Nếu process bị kill sau khi file được tạo nhưng trước khi transaction repository bắt đầu, file chưa đăng ký có thể còn lại. Không có operation journal bền vững và process-kill/restart recovery chưa được kiểm thử.

## Baseline và nguyên nhân

Audit event `docs/reports/artifacts/full_application_audit/output_workflow_retry_events.jsonl` ghi nhận repro cũ: batch hai part, repository lỗi ở part hai, retry toàn batch tạo **4 binary và 3 record đang hoạt động** thay vì 2. Nguyên nhân trong source là `LocalToolOutputStore.save()` import rồi đăng ký từng part tuần tự; binary được tạo trước khi gọi repository, nhưng khi repository ném lỗi thì file của part đó và những part đã lưu không được rollback. UI chỉ cập nhật `_savedItems` sau khi toàn batch thành công, nên retry không biết những artifact nào đã được tạo.

Audit issue register xác định đây là FA-07. Source hiện tại trước sửa vẫn dùng trình tự trên.

## Chính sách và implementation

Chọn **all-or-nothing** để khớp UI hiện tại: người dùng chỉ nhận một danh sách saved outputs khi toàn batch hoàn tất.

- `ToolOutputDraft.parts` là danh sách không sửa được. Trạng thái save được gắn weakly theo identity của danh sách: concurrent/double-tap cùng draft dùng chung Future; retry sau lỗi chạy lại; gọi lại sau thành công trả cùng IDs. `Expando` tự giải phóng state khi danh sách draft không còn được tham chiếu.
- Store kiểm tra tên/đuôi file khớp `DocumentFileType`, kiểm tra bytes bằng `ToolFileValidator`, rồi truyền validator tiếp vào `FileService.importBytes` để kiểm tra staged bytes trước khi publish.
- File được tạo lần lượt qua `SandboxFileService`; chỉ part hiện tại được đưa vào bước copy/validate tại một thời điểm. Mọi `FileItem` trả về được ghi vào danh sách ownership ngay sau import.
- Trước đăng ký, store kiểm tra generated IDs chưa tồn tại. `DriftFileRepository.saveBatch()` insert tất cả records trong một SQLite transaction và dùng insert không ghi đè ID đang có.
- `LocalDocumentLibrary` chỉ công bố `BatchFileRepository` qua wrapper khi delegate hỗ trợ transaction. Sau commit hoàn chỉnh, wrapper phát một notification để Home/Files refresh.
- Khi lỗi, rollback đối chiếu ID và sandbox path trước khi xóa. Record được gỡ trước, sau đó file do operation tạo mới bị xóa qua `FileService`; nếu file delete lỗi, thử lại một lần. Drift gỡ các row của batch trong transaction, không để tombstone. Không xóa record/path không khớp ownership.
- Nếu repository adapter không hỗ trợ batch, fallback lưu tuần tự và rollback theo từng ID đã xác minh. Nhánh production Drift là transactional.
- Nếu cleanup vẫn thất bại, store ném `ToolOutputBatchSaveException` chứa lỗi ban đầu và lỗi cleanup; không trả success.
- `ToolOutputSaveCancelled` hỗ trợ cancellation cooperative trước mỗi part, trước commit và giữa các lần đăng ký fallback. Không ngắt ngang một lần đọc/ghi file hoặc transaction đang chạy; màn Save hiện không có nút Cancel.

Task 05.2 `resolveSaved()` được giữ nguyên. Sau khi lưu, Preview/Open/Print/Share tiếp tục resolve bytes và metadata hiện tại theo repository ID.

## Failure injection và dữ liệu

Test dùng temporary directory, `DocumentAppDatabase.memory()` và fixture bytes tổng hợp; không dùng tài liệu người dùng.

FA-07 repro mới mô phỏng `saveBatch()` commit xong rồi ném lỗi. Sau lỗi: active records **0**, raw DB rows **0**, output binaries **0**, `.tmp/.bak` **0**. Retry tạo đúng **2 rows, 2 binaries**; gọi lại cùng draft trả cùng IDs và không tạo thêm file. Bytes nguồn giữ nguyên và bytes đọc lại khớp từng part.

Các test khác inject lỗi ở save đầu/giữa/cuối trong adapter tuần tự, lỗi import file thứ hai, bytes sai magic, bytes bị thay đổi giữa preflight và staged write, metadata callback lỗi, cancel trước part đầu và sau khi import part đầu. Test cũng kiểm tra transient delete failure được retry một lần và không để file dư.

Duplicate filenames được FileService đổi thành tên duy nhất; hai IDs và bytes vẫn tách biệt. Batch Drift bị lỗi do ID trùng được kiểm tra rollback transaction, không để lại row đầu.

## Kết quả kiểm thử

| Kiểm tra | Trạng thái | Bằng chứng |
|---|---|---|
| Single/two/multi-part save | PASS | ToolOutputStore tests; Android document journey |
| Repository failure đầu/giữa/cuối | PASS | Failure injection với adapter tuần tự |
| Batch commit xong rồi throw, retry lặp | PASS | Kiểm tra raw rows, active rows, file count và byte equality |
| Double-tap/concurrent cùng batch | PASS | Store trả cùng operation/result; đúng 2 output |
| Hai batch độc lập chạy đồng thời | PASS | Đúng 2 records và 2 files; không rollback chéo |
| Cancellation trước đầu và sau part đầu | PASS | Cooperative cancellation, sandbox rỗng sau rollback |
| Import/filesystem, staged validation, corrupt output | PASS | Inject lỗi import và bytes; không còn `.tmp/.bak` |
| Duplicate filename | PASS | Hai tên duy nhất, IDs khác nhau |
| Metadata failure và rollback | PASS | Existing batch giữ nguyên; batch lỗi bị gỡ khỏi DB/files |
| Rename/delete và output resolver Task 05.2 | PASS | Resolver trả path/bytes mới; delete trả NotFound |
| Print/Share dùng saved bytes mới nhất | PASS | `report_ui_regressions_test.dart` |
| Home notification sau batch | PASS | Local library phát một notification sau commit |
| Home refresh trên emulator | PASS | `home_refresh_android_test.dart` |
| Staged export cleanup | PASS | PDF-to-image export suite; ownership cleanup hiện hành |
| Process kill/restart giữa file import và DB commit | NOT TESTED | Không có operation journal bền vững |
| Cleanup khi OS liên tục từ chối xóa file | NOT TESTED | Lỗi được trả về, nhưng không thể đảm bảo xóa trong filesystem failure kéo dài |
| Full structural reopen mọi loại output trong batch | PARTIAL | Store kiểm tra magic bytes/readback; Android journey parse PDF. DOCX/XLSX/PPTX batch không được mở lại trong test này |
| Android/iOS Profile/performance, thiết bị thật | NOT TESTED | Android debug integration chạy; không có Profile benchmark cho Task 05.3 |
| Peak allocation/RSS và lock wait riêng cho ToolOutputStore | NOT TESTED | Không đo được bằng harness hiện tại |

Chạy bộ host liên quan:

```text
flutter test --no-pub \
  test/services/tool_output_store_test.dart \
  test/report_ui_regressions_test.dart \
  test/services/pdf_to_image_export_test.dart \
  test/services/local_document_library_notifications_test.dart \
  test/core/file_safety_test.dart \
  test/core/storage_contract_test.dart \
  test/services/library_recovery_test.dart \
  test/services/report_regressions_test.dart
```

Kết quả combined: **55 passed, 1 skipped**. Sau khi đổi test FA-07 sang adapter batch commit-then-throw, ToolOutputStore suite chạy lại riêng: **11/11 passed**.

Android emulator (debug, Android 17/API 37):

- `flutter test --no-pub integration_test/document_journeys_test.dart -d emulator-5554` — **pass**; saved PDF mở lại và parse annotation được.
- `flutter test --no-pub integration_test/home_refresh_android_test.dart -d emulator-5554` — **pass**; Home hiển thị document sau repository save.

`flutter analyze --no-pub`: **No issues found**. `dart format`: pass. `git diff --check`: **pass tại lần kiểm tra cuối**.

## Hiệu năng và storage

Host Windows, debug test, fixture 4 KiB mỗi output, 5 mẫu mỗi batch size. Lần đo cuối: median **8.99 ms** cho 1 part, **16.48 ms** cho 2 parts, **78.54 ms** cho 10 parts; lần gọi lại cùng draft khoảng **31 µs**. Các lượt chạy host khác dao động đáng kể, nên đây không phải p95 và không dùng để tuyên bố tăng tốc. Audit baseline không có timing cùng fixture để so sánh trước/sau.

Trong 5 lượt benchmark cho từng cỡ 1/2/10, lưu 65 files với tổng payload **266,240 bytes**. Sau khi hoàn tất không còn `.tmp/.bak`; lock file ổn định của `AtomicFileWriter` được giữ theo thiết kế. Store không gom toàn batch bytes vào một list riêng, nhưng `FileService`/`AtomicFileWriter` vẫn tạo snapshot cho part hiện tại. Peak memory chưa được đo.

## Files thuộc Task 05.3

- `lib/core/src/database/file_repository.dart` — optional batch repository contract.
- `lib/core/src/database/drift_file_repository.dart` — transactional insert và discard batch.
- `lib/src/services/local_document_library.dart` — batch notification adapter. File này đã có thay đổi Task 05.1; phần Task 05.3 chỉ bổ sung adapter batch, giữ nguyên các thay đổi trước.
- `lib/src/services/tool_output_store.dart` — all-or-nothing save/retry, ownership rollback, cancellation và validation. Giữ nguyên Task 05.2 `resolveSaved`.
- `test/services/tool_output_store_test.dart` — failure injection, idempotency, concurrency, validation, notification, resolver và benchmark. Đây là test file dirty/untracked có sẵn trong worktree; nội dung Task 05.2 được giữ.
- `docs/reports/documentapp_task_05_3_batch_save_report.md` — báo cáo này.

Các thay đổi Task 05.1/05.2 và các file dirty khác trong worktree không bị reset hoặc ghi đè.

## Giới hạn còn lại

Filesystem và Drift không chia sẻ ACID transaction. Failure injection chứng minh rollback khi process còn chạy và cleanup operations thành công; nó không chứng minh crash consistency. Kill process trong khoảng từ lúc file import xong đến trước commit DB có thể để lại file chưa đăng ký. Tương tự, nếu cả hai lần delete đều bị OS từ chối, store báo lỗi cleanup nhưng file có thể còn. Khắc phục hai trường hợp này cần durable journal/reconciliation và kiểm thử process recovery; scope hiện tại không thêm journal hoặc đổi schema.

Vì vậy kết quả là **FA-07 được xử lý cho retry và lỗi runtime có thể rollback; crash/restart và filesystem cleanup failure vẫn là gate chưa đạt**. Không tuyên bố batch save crash-atomic.
