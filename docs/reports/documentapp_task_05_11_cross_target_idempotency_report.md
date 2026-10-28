# TASK 05.11 — Cross-target save idempotency

## 1. Tóm tắt

Đã sửa RA-03 trong `LocalToolOutputStore`: cache của một `parts` list giờ nằm trong cache yếu của chính store instance, nên hai store khác target không thể dùng chung Future hay kết quả đã lưu. Lưu cùng draft qua hai target tạo hai nhóm `FileItem`, repository rows và binaries độc lập. Trong cùng store, save tuần tự và đồng thời vẫn chia sẻ operation/result.

**Verdict: PASS trong hợp đồng per-store được mô tả dưới đây.** Full host suite vẫn có hai test RA-04 đã biết, không thuộc Task 05.11 và không bị sửa.

## 2. Repro RA-03 trước sửa — Windows

Test tổng hợp dùng một danh sách hai PDF parts, hai store, hai `SandboxFileService`, hai repository và hai SQLite database riêng.

Trong [`ra03_baseline_windows.log`](artifacts/task_05_11/ra03_baseline_windows.log):

- Draft parts identity: `986321527`; Store A/B: `861094872` / `543229541`.
- Target A: `C:\Users\dangh\AppData\Local\Temp\tool-output-target-a-34703b35\sandbox`.
- Target B: `C:\Users\dangh\AppData\Local\Temp\tool-output-target-b-499e60c6\sandbox`.
- Repository A/B identity: `287545283` / `374769438`.
- A trả IDs `file-1793155693110970-9f9c4a9d9abde514d5bde6120c7c831b` và `file-1793155693135379-cea4755cc693dd3eaaf5f28b17da0eec`.
- B trả lại đúng hai ID và path của A; row counts A/B là **2/0**, binary counts là **2/0**. Test thất bại vì B không có rows/binaries của chính nó.
- Hashes ở A: `shared.pdf` = `c18dc2e77bce73f1ae602eedff41dd8b33f83916e85a2936f3c4e173d15c6834`; `shared-copy.pdf` = `16597140ab892d83a3c7d980eadd5862ca5b2e549b124edf459e233fb0da0b48`.

## 3. Nguyên nhân

Trước sửa, top-level `Expando<_ToolOutputSaveState>` được key chỉ bằng identity của `List<ToolOutputPart>`. Nó giữ cả pending Future và completed `FileItem`s mà không phân biệt `LocalToolOutputStore`, FileService, repository hay target. Store B vì vậy lấy lại state thành công của A và bỏ qua toàn bộ import/commit cho B.

Failure không được cache vĩnh viễn: khi Future hoàn tất, `pending` được xóa. Kết quả thành công thì được giữ lại theo parts identity. Lỗi nằm ở phạm vi cache, không nằm trong transactional `saveBatch` hoặc rollback của Task 05.3.

## 4. Thiết kế sau sửa và target contract

Cache nay là hai `Expando` lồng nhau:

```text
store identity (weak key)
  └── parts-list identity (weak key)
        └── pending/completed operation state
```

`LocalToolOutputStore` giữ target configuration trong các trường `final`; instance không thể được retarget sau khi tạo. Khi dùng cấu hình mặc định, preview có `const LocalToolOutputStore()` và resolve về `LocalDocumentLibrary.instance`, nên UI mặc định dùng cùng operation scope. Với custom target, caller giữ lại cùng store instance cho double-tap/retry của cùng một logical save.

Hai store instance khác nhau là hai logical save scopes, kể cả khi được cấu hình với cùng FileService/repository. Kiểm thử xác nhận hai store cùng target tạo hai output riêng; FileService lock tuần tự hóa filesystem operation, còn repository không có idempotency operation key để gộp hai instance. Vì vậy cross-instance dedupe không được hứa hẹn. Call site production hiện dùng default canonical store; các nơi tạo store tường minh trong code tìm được là test/integration.

Weak `Expando` không giữ store hay parts list sống vô hạn. Pending được bỏ khi Future settle; lỗi không thành completed result. Operation cache chỉ sống trong process, không phải durable journal.

## 5. Kết quả trước/sau

Sau sửa, cùng phép thử trả hai IDs riêng cho B, mỗi target có **2 repository rows và 2 binaries**, và cả hai target đều có đúng hai hashes fixture như baseline. Paths của A đều dưới sandbox A; paths của B đều dưới sandbox B. Bản ghi sau sửa: [`ra03_after_windows.log`](artifacts/task_05_11/ra03_after_windows.log).

Test còn lưu `identityHashCode` của draft, stores và repositories; canonical temporary paths; IDs/paths từng part; row/file counts; byte lengths; SHA-256. Fixture chỉ là synthetic PDF header bytes được chấp nhận bởi validator, không chứa dữ liệu người dùng.

## 6. Same-target idempotency và content revision

- Cùng store + cùng parts list, save tuần tự trả cùng IDs và không tăng rows/files.
- Double-tap/concurrent save cùng store + cùng parts list chia sẻ pending Future; test hiện có xác nhận đúng một batch được ghi.
- Một parts list identity mới là một logical save mới, kể cả khi dùng lại cùng part objects/bytes.
- `ToolOutputDraft.parts` là unmodifiable, nhưng `Uint8List` bên trong part có thể bị caller sửa. Kiểm thử xác nhận Save không sửa source bytes; sau lần thành công, replay cùng parts identity trả output bytes/IDs của commit đầu. Nội dung đã sửa được lưu bằng draft/parts list identity mới.

## 7. Cross-target concurrency, rollback và retry

Hai hướng failure injection chạy đồng thời với cùng draft:

1. A `saveBatch` commit-then-throw, B thành công.
2. B commit-then-throw, A thành công.

Ở cả hai hướng, target lỗi sau rollback có **0 rows, 0 binaries và 0 metadata-persist callback**; target thành công giữ đúng **2 rows, 2 binaries**. Retry chỉ trên target lỗi tạo hai IDs/path riêng. Re-save target đã thành công giữ IDs cũ, không gọi metadata persistence thêm. Source fixture bytes không đổi.

Rollback tiếp tục dùng `created` items, FileService và repository gắn với operation hiện tại. Không có state hay ownership list dùng chung giữa hai store; rollback A không thể xóa output B.

## 8. Hợp đồng nhiều store cùng target

Một test chia sẻ chính xác cùng FileService và repository giữa hai store instances. Save/replay trong từng instance trả ID ổn định; lần save đầu của store thứ hai tạo một logical output khác (`shared-target (1).pdf`), tạo một row/file mới. Đây là chủ ý của per-store operation identity, không phải cơ chế dedupe theo filename. Caller muốn retry cùng logical operation phải giữ nguyên store instance.

## 9. Regression Task 05.3 — FA-07

`ToolOutputStore` suite giữ nguyên batch all-or-nothing, failure đầu/giữa/cuối, commit-then-throw rollback, retry, duplicate filename, cancellation, transient delete retry, notification và output resolver tests. Kết quả cuối: **15/15 passed**. Repository batch conflict test xác nhận Drift rollback vẫn hoạt động. Không sửa `DriftFileRepository`, transaction hay policy batch.

## 10. Regression Task 05.9/05.10 — RA-02/RA-01

Focused suite chạy lại sidecar ownership, `.bak`/`.tmp`, recovery, storage contract, concurrent rename và same-name containment. Android `storage_safety_android_test.dart`: **2/2 passed**, bao gồm traversal, symlink, concurrent rename và sidecar/recovery ownership.

Không sửa `AtomicFileWriter`, `SandboxFileService.rename()` hay operation lock. Hai full-host RA-04 assertions tiếp tục được giữ nguyên.

## 11. Platform results

- **Windows:** Exact baseline repro FAIL trước sửa; cùng test PASS sau sửa. Sequential, reverse-order, cross-target concurrent, rollback/retry và same-target store-scope cases đều chạy trên temp roots riêng.
- **Android emulator:** `document_journeys_test.dart` **1/1 passed**; `storage_safety_android_test.dart` **2/2 passed**. Đây là emulator verification, không phải physical-device test.
- **iOS:** NOT TESTED; không có macOS/iOS runtime trong môi trường Windows.

## 12. Test/analyzer results

- ToolOutputStore host tests: **15 passed**.
- Focused output/library/preview/storage regression group trên source cuối: **92 passed, 2 skipped, 0 failed**.
- Android integrations: **3 passed, 0 failed**.
- Full host suite: **784 passed, 26 skipped, 2 failed**. Hai failure duy nhất là RA-04 trong `test/word_pdf/word_pdf_storage_test.dart`; chúng kỳ vọng temp folder rỗng nhưng còn `.documentapp-operation.lock`, đúng như storage coordination contract. Chi tiết tại [`full_host_test.log`](artifacts/task_05_11/full_host_test.log). Đây không được gọi là full-suite PASS.
- `flutter analyze --no-pub`: **No issues found**.
- `dart format --output=none --set-exit-if-changed`: pass; `git diff --check`: pass.

## 13. Files thay đổi

Task 05.11 chỉ thêm/sửa:

- `lib/src/services/tool_output_store.dart` — cache state scoped theo store rồi parts identity.
- `test/services/tool_output_store_test.dart` — exact baseline/after repro, target concurrency/failure/retry, same-target contract và content revision.
- `docs/reports/artifacts/task_05_11/ra03_baseline_windows.log`.
- `docs/reports/artifacts/task_05_11/ra03_after_windows.log`.
- `docs/reports/artifacts/task_05_11/full_host_test.log`.
- Báo cáo này.

Các dirty changes Task 05.9/05.10 được giữ nguyên. Full host suite viết lại hai benchmark timing JSON ngoài scope; cả hai đã được khôi phục đúng nội dung tracked ban đầu. Không đổi UI, document engine, SDK/dependencies, và không commit/push.

## 14. Giới hạn còn lại và verdict

Cache theo store instance không durable qua process restart. Hai store instances riêng cùng target không dedupe; repository/file lock không có operation identity để ngăn chúng tạo hai logical outputs. Đây là contract đã kiểm tra và code UI mặc định giữ một canonical store cho cùng preview/save flow; custom caller phải giữ cùng instance giữa retry.

**Verdict: PASS cho RA-03 theo per-store operation contract.** Cross-target isolation, same-store idempotency, concurrent calls, failure isolation/retry, FA-07, RA-01, RA-02 và Android integration đều có bằng chứng pass. Hai RA-04 failures trong full suite vẫn mở và không thuộc phạm vi Task 05.11.
