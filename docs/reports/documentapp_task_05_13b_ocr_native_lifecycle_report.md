# TASK 05.13B — Native Tesseract OCR Handle Lifecycle

## Phạm vi

Sửa lifecycle của native `TessBaseAPI` Android trong local fork `flutter_tesseract_ocr 0.4.31`. Không thay OCR engine, Dart API, model, AAR, iOS implementation, OCR preprocessing hay UI. Không sửa storage workflow.

## Nguyên nhân

Plugin trước đây khởi tạo native API theo từng request mà không có ownership/serialization rõ ràng xuyên suốt nhận dạng, đổi ngôn ngữ và detach engine. Điều này khiến việc giải phóng native handle phụ thuộc vào cleanup không xác định của JNI/GC; các native call đồng thời cũng không được bảo vệ bằng một owner thread duy nhất.

## Thay đổi

- Đưa đúng package `flutter_tesseract_ocr 0.4.31` đã resolve từ pub.dev vào `third_party/flutter_tesseract_ocr/`; lưu nguồn, license và SHA-256 archive trong `UPSTREAM_NOTICE.md`. Chỉ dependency này chuyển từ hosted sang path; version giữ nguyên, không có transitive upgrade.
- `OcrNativeWorker` tuần tự hóa native OCR trên một worker thread. Callback được chuyển về main thread, phát tối đa một lần và bị bỏ sau detach.
- `TesseractSession` giữ tối đa một `TessBaseAPI`: dùng lại khi data path/ngôn ngữ không đổi; khi đổi thì đợi request trước xong, recycle handle cũ rồi mới tạo handle mới. Chỉ publish API sau khi `init` thành công.
- Recognition/configuration/stop failure giải phóng handle. Nếu `recycle()` lỗi, session giữ trạng thái sở hữu không an toàn và từ chối reuse, double recycle hoặc mở handle mới chồng lên handle chưa được giải phóng.
- Khi Flutter engine detach, ngừng nhận request, bỏ việc đang chờ, để native request đang chạy tự kết thúc rồi enqueue cleanup trên cùng worker. Callback muộn bị bỏ.
- MethodChannel báo lỗi ổn định cho invalid arguments, detach, khởi tạo OCR thất bại và lỗi OCR.

## Kết quả đo

Emulator `emulator-5554`, Android 17/API 37, profile build; cùng bộ ảnh synthetic English/Vietnamese, năm lần đổi language được yêu cầu.

| Chỉ số | Baseline | Sau sửa |
|---|---:|---:|
| Language switches hoàn tất | 5/5 | 5/5 |
| CER English / Vietnamese | 0% / 0% | 0% / 0% |
| Trung vị OCR latency | 441 ms (9 mẫu) | 399 ms (10 mẫu) |
| RSS delta tại các điểm lấy mẫu | 227,934,208 bytes | 28,573,696 bytes |
| Invalid-language init rồi retry English | Không inject | Lỗi đúng mã, retry thành công |

Latency không phải A/B cùng số mẫu: post-fix có thêm lần inject lỗi và retry. Trung vị post-fix được tính lại đúng theo giá trị giữa của 10 mẫu (399 ms); harness trước đó lấy phần tử giữa phía trên (404 ms). Không kết luận có tăng tốc từ các trung vị này. RSS là RSS của process được lấy thưa tại ranh giới request, không phải native heap hoặc peak chính xác; hai lượt đo đơn lẻ không chứng minh mức giảm memory có ý nghĩa thống kê.

Sau sửa, logcat ghi **11 successful init, 11 explicit recycle, 0** cảnh báo `TessBaseAPI was not terminated using recycle()`. Trong 11 recycle có 10 handle đã dùng xong và candidate của lần init lỗi; handle cuối vẫn được worker sở hữu vì probe kết thúc khi Flutter engine còn attached. Baseline probe ngắn không ép GC và không có cảnh báo trong logcat đã lưu; vì vậy không dùng nó để định lượng số handle bị rò rỉ. Báo cáo cũ của audit ghi nhận cảnh báo finalizer trong workload dài hơn, nhưng đó không phải phép đo A/B của cùng lượt này.

## Kiểm thử

- JDK-only native lifecycle contract harness: **6 nhóm pass** — cùng language reuse/đổi language theo thứ tự, init fail + retry, recognition/stop failure, recycle failure, serialization/callback, detach khi có request active/pending và thread confinement.
- Android Profile integration: pass, năm language switch, hai request đồng thời, cancellation giữa các trang, dọn temp và hash ảnh nguồn không đổi; English/Vietnamese CER đều 0%.
- Invalid language injection trả `ocr_initialization_failed`; request English tiếp theo thành công.
- Flutter analyzer: **No issues found** sau khi thêm cấu hình lint hẹp cho local fork; Dart API/source upstream không bị sửa để làm sạch lint.
- Full host suite: **786 passed, 26 skipped, 1 failed**. Failure duy nhất là test ngoài scope `test/services/library_recovery_test.dart`, “startup preserves an ambiguous legacy DOCX backup without adopting it”. Test tạo DOCX ZIP riêng cho expected value sau khi lưu backup rồi so sánh mọi byte; byte timestamp ZIP khác một giây (118/117), cho thấy fixture không deterministic. Không có file storage/test đó được sửa trong TASK 05.13B.
- Chạy riêng test storage bị fail: **pass**, phù hợp với failure chỉ xuất hiện khi lịch chạy suite khiến hai lần tạo ZIP rơi qua ranh giới giây.

Evidence: [baseline metrics](artifacts/task_05_13b/task_05_13b_baseline.json), [post-fix metrics](artifacts/task_05_13b/task_05_13b_after.json), [baseline logcat](artifacts/task_05_13b/baseline_logcat.txt), [post-fix logcat](artifacts/task_05_13b/after_logcat.txt), [memory snapshot](artifacts/task_05_13b/after_meminfo_after_probe.txt).

## Files thuộc TASK 05.13B

- `pubspec.yaml`, `pubspec.lock` — dùng local fork cùng version `0.4.31`.
- `third_party/flutter_tesseract_ocr/` — upstream snapshot, notice/license, Android worker/session/plugin, local lint options và JDK lifecycle contract harness.
- `integration_test/ocr_native_lifecycle_android_test.dart`, `integration_test/ocr_native_lifecycle_driver.dart` — Android profile probe và metric export; median dùng average của hai giá trị giữa khi số mẫu chẵn.
- `docs/reports/artifacts/task_05_13b/` — baseline/after JSON, logcat và memory snapshots.
- Report này.

## Giới hạn và kết luận

- Không chạy stress 10/20 lần hoặc full Android OCR corpus: emulator chỉ còn khoảng **236 KiB SwapFree** sau probe, nên dừng theo giới hạn an toàn bộ nhớ.
- Không có native heap profiler/heapprofd; RSS sample không thể chứng minh native allocation đã được thu hồi.
- Detach được kiểm tra bằng fake-native lifecycle contract; chưa cưỡng bức detach engine trong runtime Android với TessBaseAPI thật.
- Chưa chạy iOS hoặc thiết bị Android vật lý.
- Full host suite không hoàn toàn xanh do một assertion timestamp ZIP không liên quan như ghi ở trên; toàn bộ các test còn lại pass hoặc skip theo suite.

**Kết luận: PARTIAL.** Handle ownership, serialization, switch, failure recovery và detach ordering đã có kiểm tra contract; Android workload thực tế pass. Cần profile native heap và Android engine-detach thực trên môi trường có đủ memory trước khi tuyên bố leak-free hoặc hoàn tất toàn bộ RA-05.
