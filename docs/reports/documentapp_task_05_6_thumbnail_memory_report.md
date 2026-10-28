# Task 05.6 — Thumbnail Memory & Cache Optimization

## Kết luận

FA-14 được xác nhận là **chi phí cấp phát tạm thời cao khi tạo image thumbnail**, nhưng phép đo không chứng minh memory leak. Đường cũ giải mã ảnh đầy đủ rồi mới resize. Đường mới đọc metadata trước, giới hạn kích thước nguồn, và yêu cầu Flutter image codec decode trực tiếp về kích thước preview. Cache thumbnail vẫn ở RAM, giới hạn 64 mục; không có thumbnail cache trên disk.

Trên Android Profile emulator cùng fixtures tổng hợp:

| Fixture | Trước: cold-service median | Sau: cold-service median | Thay đổi |
|---|---:|---:|---:|
| 12 MP, 4000×3000, 5 mẫu | 1,603 ms | 115 ms | khoảng 13.9× nhanh hơn |
| 24 MP, 6000×4000, 2 mẫu | 3,283.5 ms | 280 ms | khoảng 11.7× nhanh hơn |

Các phép đo có ít mẫu, nhất là 24 MP; đây là kết quả quan sát trên một emulator, không phải p95 hay cam kết cho thiết bị khác.

## Nguyên nhân và giới hạn của kết luận bộ nhớ

image.decodeImage() trước đây dựng bitmap ở độ phân giải đầy đủ trước khi copyResize() thu nhỏ về cạnh 288 px. Dung lượng RGBA danh nghĩa là khoảng 48 MB cho 12 MP và 96 MB cho 24 MP, ngoài overhead decoder và các bản sao trung gian. Một lần đo Profile đầu tiên lấy mẫu RSS tăng khoảng **221.2 MiB** với 12 MP và **443.1 MiB** với 24 MP.

RSS được lấy mẫu mỗi 5 ms bằng ProcessInfo.currentRss. Đây không phải peak allocator/native memory chính xác và có thể bỏ lỡ spike ngắn. Các mẫu lặp cũng thay đổi mạnh do GC và memory allocator; RSS cuối của một process chạy cả legacy decoder, codec A/B và nhiều fixtures không được dùng để kết luận leak hoặc mức giảm bộ nhớ bền vững.

Cold sample đầu tiên sau sửa ghi sampled RSS delta **11.1 MiB** cho 12 MP và **21.4 MiB** cho 24 MP, lần lượt thấp hơn khoảng 95% so với cold baseline của lần chạy đó. Đây là sampled process-RSS delta, không phải giới hạn peak memory được bảo đảm.

## Implementation

### Decode có kích thước đích

- ImageDescriptor.encoded đọc metadata và kiểm tra dimensions/pixel budget trước khi decode frame.
- instantiateCodec(targetWidth/targetHeight: ...) tạo frame tối đa 288 px ở cạnh dài; không tạo bitmap Dart kích thước nguồn rồi resize.
- Codec, descriptor, buffer và frame được dispose trong finally.
- Ảnh hỏng/không hỗ trợ trả về placeholder thumbnail; file nguồn vẫn mở theo luồng tài liệu thông thường.
- Không dùng decoder trong compute: thăm dò codec Flutter trong worker isolate đã gây native SIGSEGV trên Flutter 3.47.8 / Android 17. Thử nghiệm đó không được đưa vào production. Đường production giữ codec ở root isolate và service tiếp tục tuần tự hóa công việc.

### Budget đầu vào và output

- Tối đa **64 MiB** encoded bytes mỗi ảnh, kiểm tra metadata trước lần đọc và xác minh lại kích thước bytes sau khi đọc.
- Tối đa **48 MP** cho một ảnh trước khi decode frame.
- Thumbnail ảnh/PDF tối đa **288 px** ở cạnh dài.
- PNG thumbnail tối đa **512 KiB**.
- Profile fixtures 12 MP và 24 MP pass. 48 MP không chạy: baseline 24 MP đã tạo sampled RSS spike rất lớn trên emulator có khoảng 1.92 GiB RAM; do đó không dùng thử nghiệm lớn hơn để gây áp lực bộ nhớ.

### Cache và file safety

- Giữ đọc file qua SandboxFileService; không dùng đường dẫn thô để bỏ qua lớp sandbox. Uint8List từ service được tái sử dụng, tránh copy toàn bộ encoded bytes không cần thiết.
- Cache RAM giữ tối đa 64 Future/thumbnail, dedupe request cùng key, tuần tự hóa công việc và dùng key path + size + modifiedAt + grid-v3.
- Không ghi thumbnail ra disk; benchmark xác nhận diskThumbnailBytes = 0.
- invalidate(FileItem) xóa mục theo path khi save, rename hoặc delete. FutureBuilder có key metadata để bỏ snapshot cũ khi file thay đổi.
- Regression Profile tạo 70 ảnh riêng; số entry sau eviction là đúng **64**.

## Fidelity và các loại tài liệu

- Ảnh dọc/ngang giữ aspect ratio và không vượt 288 px.
- Unit test kiểm tra EXIF orientation 1, 3, 6, 8; PNG alpha được giữ nguyên; ảnh malformed/truncated không làm hỏng luồng mở file.
- Source bytes không bị sửa trong benchmark. Cache lifecycle kiểm tra save cập nhật preview, rename vẫn có preview, delete bỏ preview.
- DOCX/XLSX/PPTX tiếp tục dùng OOXML embedded thumbnail hoặc text excerpt hiện có; không mở toàn bộ document engine để dựng thumbnail.
- PDF vẫn chỉ render **trang đầu**. Kích thước render nay giới hạn cạnh dài 288 px; trước đó fullWidth: 288 có thể tạo trang dọc 288×841. Fixture một trang và ba trang đều tạo preview 204×288; preview nhiều trang trùng trang đầu.
- Output PNG của target codec lớn hơn output legacy trong stress fixture: 161,912 so với 112,073 bytes ở 12 MP và 148,280 so với 98,328 bytes ở 24 MP (tăng khoảng 45–51%). Cả hai đều dưới giới hạn 512 KiB. Fixture có pattern tần số cao, nên pixel-wise khác biệt giữa hai kernel downsample không được diễn giải thành sai lệch chất lượng ảnh chụp thực tế. Chưa có bộ ảnh camera thực để đánh giá cảm nhận thị giác.

## Files

- lib/src/services/document_thumbnail_service.dart — target-size decode, budgets, PDF page bounds, eviction/invalidation và FileService read path.
- lib/src/screens/app_page_widgets.dart — FutureBuilder key theo path/size/modified time để loại preview snapshot cũ.
- lib/src/screens/home_page.dart, lib/src/screens/file_actions.dart, lib/src/screens/document_editor_menu.dart, lib/src/screens/document_editor_word_output_actions.dart, lib/src/screens/document_editor_word_save.dart, lib/src/screens/non_word_document_editor_page.dart — gọi invalidation tại các thao tác save/rename/delete liên quan.
- test/services/document_thumbnail_service_test.dart — aspect ratio, EXIF, alpha, malformed data và budget tests.
- integration_test/document_thumbnail_memory_android_test.dart, integration_test/document_thumbnail_memory_driver.dart — Profile A/B, cache lifecycle, document previews và metrics.
- docs/reports/artifacts/thumbnail_memory/android_profile_baseline_production_first.json — baseline có production service chạy trước A/B.
- docs/reports/artifacts/thumbnail_memory/android_profile_after_final.json — kết quả Profile cuối sau lint fix.

Một số màn hình trong danh sách cũng có thay đổi storage-safety từ Task 05.1 trong worktree trước khi bắt đầu Task 05.6. Các thay đổi đó được giữ nguyên; báo cáo này chỉ quy phần cache invalidation của chúng cho Task 05.6, không quy toàn bộ diff của file cho task này. Không có document engine, dependency, SDK hoặc document format nào được thay đổi.

## Verification

- dart format trên bốn file Dart của Task 05.6: pass, không cần format thêm.
- flutter analyze --no-pub: **pass — No issues found**.
- Unit test thumbnail service: **5 passed**.
- Focused regression (thumbnail, Home, settings, file safety, repository notifications): **44 passed, 1 skipped**.
- Android Profile flutter drive trên emulator-5554 (Android 17/API 37, 1080×2400): **pass**. 5 mẫu 12 MP, 2 mẫu 24 MP; kiểm tra cache eviction 70→64, ảnh alpha/EXIF, Office previews, PDF first-page preview, save/rename/delete, dedupe và source immutability.
- git diff --check: pass. Git có in cảnh báo LF→CRLF cho một số file đã dirty từ trước; không có whitespace error.

Log giải mã JPEG incomplete xuất hiện đúng tại fixture ảnh cắt cụt dùng để test fallback; integration test vẫn pass. Build cũng in cảnh báo Flutter sắp bỏ hỗ trợ một số phiên bản Gradle/AGP/Kotlin hiện có; task này không nâng các phiên bản đó.

## Chưa kiểm chứng

- Không có thiết bị Android vật lý low-RAM hoặc iOS runtime trong môi trường này.
- 48 MP không benchmark; budget source vẫn chặn trên 48 MP nhưng hiệu năng/peak memory ở ngưỡng này chưa được đo.
- Không quay Home scroll hoặc đo frame-time/p95 trong UI. Benchmark tập trung service và không khẳng định trải nghiệm mọi danh sách luôn không jank.
- RSS sampling 5 ms không phải peak native allocation profiler; không thể dùng số liệu này để chứng minh leak hoặc bảo đảm peak memory.
- Chưa A/B fidelity trên ảnh camera tự nhiên, nhiều JPEG color profile hoặc các format ngoài fixture. Output target codec có kernel khác legacy và PNG có thể lớn hơn trong fixture, dù vẫn trong budget.

Task 05.6 hoàn tất; không có thao tác Git reset/clean/checkout/commit/push.
