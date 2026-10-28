# Confirmed blockers — audit-only

Kiểm chứng 2026-10-27 trên Windows, bằng fixture tự tạo trong thư mục temporary.

- **FA-01 / P1 / confirmed safety boundary defect**: `SandboxFileService._fileFor` kiểm tra tiền tố chuỗi mà không normalize parent segments. Path Windows `root\..\sentinel.pdf` vượt sandbox; probe đã đọc `[1,2,3]`, ghi `[9]`, xóa thành công file sentinel ngoài root. Chưa chứng minh remote exploit hoặc caller UI không đáng tin có thể cung cấp path đó. Không đụng file người dùng.
- **FA-02 / P1 / confirmed data loss in service concurrency**: hai `rename` đồng thời tới `target.pdf` trả hai `FileItem` thành công, thư mục chỉ còn một binary. Tái hiện trong cả hai probe runs. Chưa chứng minh UI hiện tại cho phép cùng race trên một isolate; core service chưa giữ contract không ghi đè khi concurrent.
- **FA-03 / P2 / confirmed exception**: settings `{"showThumbnails":"yes"}` ném `TypeError`, không về defaults. `_restoreSettings` không bắt exception này.
- **FA-04 / P2 / confirmed distortion**: chữ ký ảnh 200×50 đặt vào `placement` 100×100 được lưu aspect 1.0 thay vì 4.0; default placement đã giữ tỉ lệ nhưng selected placement chưa giữ.
- **FA-05 / P1 / confirmed print content loss**: `buildWordPrintPdf` gọi Syncfusion `createTemplate` từ page content, không mang theo image-stamp annotation. Render PDFium: source có 16.281 red pixels và 1 annotation; output có 0 red pixels và 0 annotation. Đã xem hai ảnh `signed_pdf_before_print.png` / `signed_pdf_after_print.png`; nội dung chữ còn, stamp biến mất. Không thay đổi PDF nguồn.
- **FA-06 / P1 / confirmed stale print target**: widget probe chạy Save → Open → thay file đã lưu → Back → callback Print. `WordPrintSheet.pdf` dùng bản gốc (`usesOriginal=true`) và không dùng bản đã chỉnh sửa (`usesCurrent=false`). Probe dùng editor-route fixture cho việc ghi file, không thay document engine. Evidence cuối: `output_stale_verified_events.jsonl`; các lần harness chưa chờ route không được dùng làm bằng chứng product.
- **FA-07 / P2 / confirmed partial output and retry duplication**: sau lỗi repository được inject ở output thứ hai rồi retry, có 4 binary và 3 record thay vì 2 output. Evidence: `output_workflow_retry_events.jsonl` (ca batch).

Evidence chính: `adversarial_windows_events.jsonl`. Probe source chỉ nằm trong scratch tách biệt. Không sửa production hoặc test project.
