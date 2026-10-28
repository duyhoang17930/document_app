# TASK 05.10 — Same-name rename sandbox validation

## 1. Tóm tắt

Đã sửa RA-01 trong `SandboxFileService.rename()`. Trước đây nhánh đổi tên thành chính tên hiện tại trả về ngay, khiến một `FileItem` trỏ ra ngoài sandbox có thể nhận kết quả thành công. Nay source path được xác thực qua sandbox, symlink và filesystem trước khi no-op được chấp nhận. No-op hợp lệ trả lại chính `FileItem`, không gọi repository callback và không tạo staging file.

## 2. Tái hiện baseline trên Windows

Đã chạy regression test trước khi sửa với sentinel ngoài sandbox có bytes `[7, 8, 9]`. Gọi `rename(item, item.name)` trả về `Future<FileItem>` thành công thay vì ném `PermissionFailure`. Log: [`ra01_baseline_windows.log`](artifacts/task_05_10/ra01_baseline_windows.log).

Sau sửa, test xác nhận external path bị từ chối trước repository callback; sentinel giữ nguyên bytes và SHA-256. Kiểm thử cũng xác nhận traversal và sibling-prefix không được xem là đường dẫn con hợp lệ.

## 3. Nguyên nhân và thứ tự validation

Nguyên nhân là `_renameLocked` kiểm tra `safe == item.name` trước khi gọi `_fileFor(item)`. Vì vậy cùng tên có thể bypass kiểm tra location, containment và symlink.

Thứ tự hiện tại:

1. Chuẩn hóa và xác thực tên/extension.
2. `_fileFor(item)` xác thực loại location, absolute path, traversal, containment theo Windows/POSIX, symlink từng segment và namespace lock.
3. Nếu cùng tên, kiểm tra filesystem target thực tế: phải tồn tại, là regular file và basename phải khớp metadata (case-insensitive trên Windows, exact trên POSIX).
4. Chỉ sau đó trả về no-op hợp lệ.
5. Với rename thực sự, giữ nguyên recovery, target validation, exclusive file locks, filesystem rename và repository commit/rollback hiện có.

Không dùng tên hoặc metadata `FileItem` riêng lẻ để chứng minh ownership. Missing source trả `NotFoundFailure`; directory và metadata không khớp bị từ chối bằng `PermissionFailure`.

## 4. No-op và tính toàn vẹn dữ liệu

Test host và Android kiểm tra cùng một `FileItem` được trả về, bytes/hash và metadata giữ nguyên, các entry trong thư mục không đổi, repository callback không chạy và repository row không đổi. Điều này cũng xác nhận valid no-op không tạo staging file và không đụng `.documentapp-storage-v1`, ownership manifest hay operation lock.

## 5. Security edge cases và locking

Regression coverage gồm external absolute path, traversal, sibling-prefix, symlink escape, missing source, directory, metadata sai, Unicode, khác biệt case theo nền tảng, destination tồn tại, invalid name, rename thực, callback/rename behavior hiện có, retry và kiểm tra bytes sau khi bị từ chối. Tập focused cũng chạy lại storage contract, concurrent rename, atomic sidecar ownership, recovery, DOCX file store và word draft store.

`rename()` vẫn lấy directory lock trước `_renameLocked`; rename thực tiếp tục dùng exclusive file locks và callback trong directory-lock scope. No-op không chạy recovery hoặc ghi file. Phạm vi này không loại bỏ TOCTOU trước một external actor không phối hợp với lock của ứng dụng.

## 6. Regression của Task 05.1 và 05.9

Focused storage suite xác nhận RA-02 ownership/recovery tests tiếp tục pass. Android integration vẫn xác nhận `.bak`/`.tmp` độc lập được giữ nguyên, recovery artifact có ownership được xử lý đúng, và không xóa operation lock. Không sửa `AtomicFileWriter` cho RA-01.

## 7. Kết quả theo nền tảng

- **Windows:** Repro baseline pass theo nghĩa lỗi đã được tái hiện; sau sửa external/traversal/sibling-prefix/case tests pass. Symlink test bị skip vì môi trường Windows yêu cầu Administrator để tạo symlink; capability probe ghi nhận `Administrator privilege required`.
- **Android:** `integration_test/storage_safety_android_test.dart` pass **2/2**, gồm external path, traversal, symlink parent/file, no-op và sentinel checks.
- **iOS:** NOT TESTED; môi trường hiện tại là Windows, không có iOS runtime.

## 8. Kiểm thử và analyzer

- Focused host storage/security suites: **61 passed, 2 skipped, 0 failed**. Một skip là symlink trên Windows do quyền; skip còn lại thuộc test suite hiện có.
- Android storage safety integration: **2 passed, 0 failed**.
- Full host suite: **780 passed, 26 skipped, 2 failed**. Hai failure có sẵn thuộc RA-04 trong `test/word_pdf/word_pdf_storage_test.dart`: kiểm tra thư mục temporary rỗng trong khi `.documentapp-operation.lock` được giữ lại. Task yêu cầu không sửa RA-04; chi tiết ở [`full_host_test.log`](artifacts/task_05_10/full_host_test.log).
- `flutter analyze --no-pub`: lần chạy sau thay đổi production hoàn tất với `No issues found`. Lần chạy xác nhận cuối trong handoff không trả output sau hơn 35 giây và phải dừng; vì vậy không tính lần cuối đó là pass. Sau khi sửa hai lints trong integration assertion, targeted `dart analyze` cho cả ba file Task 05.10 trả `No issues found`.
- `dart format --output=none --set-exit-if-changed` trên cả ba Dart files: pass, 0 files changed. `git diff --check`: exit 0; chỉ có cảnh báo line-ending LF/CRLF của Git.

## 9. Files và phạm vi

Task 05.10 thêm/sửa:

- `lib/core/src/files/file_service.dart` — kiểm tra source trước same-name no-op và xác minh target filesystem.
- `test/core/same_name_rename_validation_test.dart` — regression/security coverage trên host.
- `integration_test/storage_safety_android_test.dart` — no-op và sandbox escape coverage trên Android.
- Báo cáo này.

Worktree đã có thay đổi chưa commit từ Task 05.9. Chúng được giữ nguyên; không có reset/clean/checkout, commit hoặc push. Không sửa RA-03/RA-04 hay document engine.

## 10. Rủi ro còn lại và verdict

RA-01 được chặn trong các trường hợp đã kiểm thử. Giới hạn còn lại là symlink test không chạy được trên Windows không elevated và iOS chưa có runtime; Android đã chạy các symlink probes. Hai test RA-04 khiến full suite chưa xanh và vẫn được giữ nguyên theo scope.

**Verdict: PARTIAL.** Fix và regression coverage RA-01 đã đạt. Giới hạn xác minh còn lại: lần `flutter analyze` cuối không trả kết quả, Windows không cấp quyền tạo symlink, và full host suite còn hai RA-04 failures ngoài scope. Targeted analyzer, format, focused host/Android tests và diff check đều pass.
