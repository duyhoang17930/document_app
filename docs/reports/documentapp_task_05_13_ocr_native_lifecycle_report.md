# TASK 05.13 — Native OCR Handle Lifecycle

## Kết luận

**CONFIRMED ISSUE / FIX BLOCKED.** Source Android của `flutter_tesseract_ocr 0.4.31` thay `TessBaseAPI` khi đổi language nhưng không recycle handle cũ tại thời điểm thay. Android runtime tái hiện warning finalizer và có hiện tượng tăng bộ nhớ trong lúc stress, nhưng chưa có heap trace/soak đủ sạch để kết luận retained native leak. Một lượt 20-switch đã chạy hết các switch, multi-page, concurrency và cancel; lượt ít can thiệp phải dừng sau 16 switch ở ngưỡng RAM an toàn.

Fix đúng cần sửa hoặc thay native plugin. Task yêu cầu xin duyệt trước khi fork/vendor, nên report dừng ở điều tra và đề xuất; không sửa production plugin, dependency, model hay engine.

## Scope và môi trường

- Flutter **3.47.8 stable**, Dart **3.13.7**.
- Dependency được resolve: `flutter_tesseract_ocr 0.4.31`; lock SHA-256 `63552ab444f3fa3b2e86485ad3a40cfcf70408fcd14cd061d87bfd3c7ff22a0e`.
- Android: emulator `emulator-5554`, Android 17/API 37, x86_64.
- Test dùng ảnh tổng hợp English/Vietnamese, không dùng tài liệu người dùng.
- Không có macOS/iOS runtime hoặc thiết bị vật lý trong lượt này.
- Pub.dev hiện liệt kê 0.4.31 là stable mới nhất. Source `master` của plugin vẫn thể hiện cùng cách tạo handle; không có bản stable mới hơn để thử như một bản sửa [danh sách phiên bản](https://pub.dev/packages/flutter_tesseract_ocr/versions), [Android plugin source](https://github.com/khjde1207/tesseract_ocr/blob/master/android/src/main/java/io/paratoner/flutter_tesseract_ocr/FlutterTesseractOcrPlugin.java).

Source đã resolve nằm trong Pub cache, không bị chỉnh sửa. Snapshot đọc trước đây nằm ở [`ocr_plugin_lifecycle_source.java.txt`](artifacts/task_05_8/ocr_plugin_lifecycle_source.java.txt); lock/version có thể kiểm tra lại trong `pubspec.lock`.

## Vòng đời thực tế

Android plugin giữ `baseApi` và `lastLanguage`. Khi ngôn ngữ đổi, nó gọi `new TessBaseAPI()`, `init(...)`, rồi ghi đè field. Handle trước không được gọi `recycle()` ở nhánh này. `OcrAsyncTask` giữ reference tới handle riêng của nó, nhận diện ảnh rồi mới gọi `stop()`. `doInBackground()` không có `try/finally`; nếu lời gọi native ném exception thì nhánh `stop()` không chạy. `onDetachedFromEngine()` chỉ recycle handle hiện đang nằm trong field.

Binary `tesseract4android-release.aar` đi kèm plugin xác nhận thêm chi tiết quan trọng: `TessBaseAPI.finalize()` phát warning `TessBaseAPI was not terminated using recycle()` rồi gọi `recycle()`. Vì vậy warning là bằng chứng đối tượng cũ tới finalization mà chưa được dispose tường minh; finalizer sau đó mới giải phóng native handle. Điều này xác nhận cleanup bị trì hoãn, **không tự chứng minh memory leak vĩnh viễn**. Tài liệu Tesseract4Android cũng yêu cầu recycle khi dùng xong và ghi rõ `TessBaseAPI` không thread-safe; `init()` có thể gọi lại trong vòng đời một instance [TessBaseAPI](https://github.com/adaptech-cz/Tesseract4Android/blob/master/tesseract4android/src/main/java/com/googlecode/tesseract/android/TessBaseAPI.java), [README](https://github.com/adaptech-cz/Tesseract4Android).

### App-side serialization và cancellation

[`ocr_service.dart`](../../lib/engines/scan/src/ocr_service.dart) có `_nativeQueue` static dùng chung các `TesseractOcrBackend` instance. Request chờ queue, kiểm tra cancel trước khi gọi MethodChannel, rồi queue tail hấp thụ lỗi để request sau vẫn chạy. Đây là serialization ở app Dart, không phải native lock trong plugin. Request timeout/cancel không hủy `AsyncTask` đang chạy; timeout giữ file input cho tới khi native future settle để tránh xóa file đang được dùng. Cancellation giữa trang chỉ ngăn trang kế tiếp.

Plugin không có API cancel, native queue/lock tường minh hay error callback bao quanh toàn bộ task. `AsyncTask.execute()` không thay thế đồng bộ hóa cho `baseApi` và cấu hình mutable đã bị đọc/ghi trên method channel. App hiện serialize luồng của mình; engine detach, plugin caller khác hoặc native exception chưa được kiểm chứng runtime.

## Bằng chứng tái hiện và đo bộ nhớ

| Probe | Kết quả | Giới hạn |
|---|---|---|
| Baseline Android Profile cũ | Log Task 05.8 có khởi tạo `eng`, `vie`, `eng` và 2 warning finalizer. | Chỉ vài lần, không đo retained heap. |
| Lượt A, Profile | Hoàn thành chuỗi English/Vietnamese, **20 lần switch luân phiên**, multi-page, hai request đồng thời qua Dart queue và cancel giữa trang. Log có **31 lần init, 30 warning finalizer**. Không có native crash trong các đoạn này. | Probe test sau đó fail ở ảnh hỏng; `reportData` không flush nên không có CER/WER/timing JSON. Lấy `dumpsys meminfo` quá dày làm chậm emulator; có Binder `EPIPE`/10.9s và không dùng RSS/PSS ở lượt này để kết luận leak. |
| Lượt B, Profile, lấy mẫu thưa | Trước OCR: Native Heap summary **25.3 MiB**, process **PSS 125.5 MiB / RSS 186.0 MiB**, MemAvailable **441.5 MiB**. Khi dừng, sau **16/20** switch lặp: process RES **668 MiB**, CPU **69.6%**, hệ thống MemFree **34 MiB**, SwapFree **124 KiB**. | Đã force-stop app test theo ngưỡng an toàn. Chưa có post-GC sample trong cùng process. |

Sau force-stop, app process không còn; MemAvailable tăng lên **653.6 MiB**, MemFree **473.5 MiB** và SwapFree **6.2 MiB**. Đây là tương quan với workload, không chứng minh phần tăng thuộc riêng TessBaseAPI. RSS/PSS bao gồm Dart, Flutter, buffers, ảnh và các phần native khác. Không có Android Studio native allocation trace/heapprofd/heap dump, nên retained native allocations chưa định lượng được.

Các mẫu meminfo dày của lượt A được giữ để truy nguyên trong [`meminfo_samples.txt`](artifacts/task_05_13/meminfo_samples.txt), nhưng không dùng làm benchmark vì chính việc lấy mẫu gây nhiễu. Mẫu an toàn ở lượt B và peak snapshot nằm ở [`meminfo_before_ocr.txt`](artifacts/task_05_13/meminfo_before_ocr.txt), [`peak_memory_sample.txt`](artifacts/task_05_13/peak_memory_sample.txt), [`system_memory_before.txt`](artifacts/task_05_13/system_memory_before.txt), [`system_memory_after_force_stop.txt`](artifacts/task_05_13/system_memory_after_force_stop.txt). Logcat của hai lượt: [`first_probe_logcat.txt`](artifacts/task_05_13/first_probe_logcat.txt), [`partial_probe_logcat.txt`](artifacts/task_05_13/partial_probe_logcat.txt).

### OCR correctness và probe thất bại

Ảnh synthetic English/Vietnamese được xác nhận trả text không rỗng ở các lần gọi của lượt A; công thức CER/WER có trong probe nhưng số liệu không được xuất do test fail ở cuối. Vì không có bộ số CER/WER trước/sau cùng fixture, report không tuyên bố accuracy không đổi dựa trên phép đo này. Báo cáo Scan/OCR trước đó có English CER/WER 4.48%/5.92% và Vietnamese 0%/0% trên corpus riêng; đó là historical reference, không phải A/B của Task 05.13.

Ảnh hỏng 4 byte bị decoder trong `image` ném `RangeError` trước khi gọi OCR backend, thay vì `OcrFailure`; do đó test lượt A kết thúc trạng thái **FAIL** tại case invalid-image, dù các bước trước đã chạy. Đây không phải lỗi TessBaseAPI và không được sửa trong scope này. Lượt B bị dừng chủ động trước khi hoàn tất; không có crash hoặc OOM được quan sát.

## Root cause và mức độ chắc chắn

- **Đã xác nhận:** language change tạo TessBaseAPI mới và mất reference field đến handle cũ mà không dispose tường minh.
- **Đã tái hiện:** finalizer warning tăng theo số instance chưa dispose; lượt A ghi 30 warnings/31 init. AAR source cho biết finalizer sau warning gọi `recycle()`.
- **Chưa xác nhận:** native memory giữ lại sau GC/quiescence, leak tăng đơn điệu qua soak, OOM/crash do language switching, hoặc mức tăng riêng do TessBaseAPI.
- **Rủi ro từ source, chưa runtime-tested:** detach có thể recycle current handle trong lúc task còn giữ reference; exception có thể bỏ qua `stop()` và không có plugin-level `finally`/error completion path.
- **Đã xác nhận ở app:** Dart queue serialize app requests và timeout không xóa input native đang dùng. Queue không dispose TessBaseAPI cũ.

## Fix options

| Hướng | Đánh giá |
|---|---|
| Recycle handle cũ khi đổi language | Hẹp, nhưng chỉ an toàn sau khi mọi task đang giữ handle đó hoàn tất. Cần native queue/lock và detach coordination; thêm một `recycle()` trước khi thay field là không đủ. |
| Một handle, gọi `init()` lại với language mới | Tesseract4Android API tài liệu hóa re-init, có thể giảm số handle. Cần kiểm thử với đúng AAR đã bundle, xác nhận biến/PSM reset và xử lý `init()` thất bại. |
| Handle theo request, `try/finally recycle()` trong worker | Lifecycle rõ nhất và tách exception, nhưng có thể tốn thời gian nạp model mỗi trang. Cần benchmark trước/sau và trả MethodChannel result đúng một lần. |
| Giữ một handle cho mỗi language | Tránh đổi init nhưng giữ đồng thời model/native state và làm tăng footprint; không phù hợp khi emulator đã chạm áp lực bộ nhớ. |
| Chờ upstream hoặc nâng package | Pub.dev hiện không có bản stable mới hơn 0.4.31; source upstream master vẫn có nhánh thay handle tương tự. Không có bản nâng cấp đã được xác minh là fix. |
| Local fork/vendor có quản lý | Hướng khả thi để sửa đúng chỗ, nhưng phải quản lý native source/AAR, license, version pin, detach/exception/thread safety và regression Android. Đây là thay dependency integration; dừng để xin duyệt. |

Khuyến nghị sau khi có duyệt: tạo fork/path dependency có source được quản lý trong repo, serialize toàn bộ thao tác native, dọn handle sau khi worker kết thúc bằng `finally`, trả lỗi channel đúng một lần, và đợi task đang chạy trước khi detach recycle. Sau đó chạy lại cùng fixture/profile với native profiler hoặc lấy mẫu thưa; không dùng sự biến mất của warning làm tiêu chí duy nhất.

## Verification

| Kiểm tra | Kết quả |
|---|---|
| `flutter analyze --no-pub` | **PASS**, không có issue. Dùng Flutter 3.47.8 hiện có. |
| Focused `test/engine_scan` + PDF Word host OCR | **17 passed, 1 skipped**. Bao gồm cancellation, hOCR geometry, searchable PDF và host Tesseract `eng+vie`. |
| Full `flutter test --no-pub` | **787 passed, 26 skipped, 0 failed**. Chi tiết ở [`full_host_suite_summary.txt`](artifacts/task_05_13/full_host_suite_summary.txt). |
| Android Profile lifecycle | Lượt A chạy đủ 20 switches nhưng tổng integration test **FAIL** ở malformed image `RangeError`; lượt B **ABORTED** ở ngưỡng bộ nhớ sau 16/20 switches. Không ghi nhận crash/OOM. |
| iOS / physical device / native allocation profiler | **NOT TESTED** — môi trường/thiết bị không sẵn có. |
| `git diff --check` | **PASS**; chỉ cảnh báo line-ending LF→CRLF ở một số worktree file có sẵn. |

Full host suite làm thay đổi hai benchmark output `after_metrics.json`; chúng được ghi lại byte-for-byte như trạng thái clean trước suite. Các thay đổi Task 05.9–05.12 và file người dùng đã xóa vẫn được giữ nguyên. Hai file probe integration tạm thời đã bỏ sau khi kết thúc đo; không còn test không ổn định trong test suite.

## Files của Task 05.13

- `docs/reports/documentapp_task_05_13_ocr_native_lifecycle_report.md` — report.
- `docs/reports/artifacts/task_05_13/*` — logcat, meminfo, peak snapshot và kết quả host suite.
- Không sửa production Dart/Java/Kotlin/Swift, dependency, lockfile, SDK, traineddata hoặc OCR/document engine.

## Hạn chế còn lại

1. Retained native memory chưa được đo bằng heap profiler; không xác nhận leak.
2. Lượt B bị dừng theo safety limit, không có PSS sau GC trong cùng process.
3. Native exception, concurrent direct plugin call, engine detach và background/resume chưa được kích hoạt an toàn/runtime.
4. CER/WER switch probe không được export; không có A/B accuracy cùng fixture.
5. Invalid-image path hiện có thể ném raw `RangeError`; để lại ngoài scope RA-05.
6. iOS source được đọc nhưng iOS runtime chưa kiểm thử; không suy rộng lỗi Android sang iOS.

## Handoff

Task dừng tại verdict **CONFIRMED ISSUE / FIX BLOCKED**. Để tiếp tục sửa, cần duyệt việc quản lý một local fork/path dependency của `flutter_tesseract_ocr 0.4.31`; không có production lifecycle patch nào được áp dụng trong task này.
