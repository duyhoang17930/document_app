# Báo Cáo Bao Phủ Kiểm Thử Tự Động Hoá (Automated Test Coverage Report)

Tài liệu này tổng hợp chi tiết mức độ bao phủ, số lượng test case đã triển khai và các lưu ý kỹ thuật đối với nhóm **"🤖 Auto"** được trích xuất từ `checklist-auto-manual.md`.

---

## 📊 1. Tổng Quan Số Liệu

| Mục | Tên danh mục | Tổng số case 🤖 Auto | Đã viết & PASS | Tỉ lệ hoàn thành |
|---|---|:---:|:---:|:---:|
| **1** | [Home](file:///D:/FAU_App/DocumentApp/document_app/test/checklist/01_home/home_test.dart) | 12 | 12 | 100% |
| **2** | [Files](file:///D:/FAU_App/DocumentApp/document_app/test/checklist/02_files/files_test.dart) | 10 | 10 | 100% |
| **3** | [Tools](file:///D:/FAU_App/DocumentApp/document_app/test/checklist/03_tools/tools_test.dart) | 20 | 20 | 100% |
| **4** | [Editor](file:///D:/FAU_App/DocumentApp/document_app/test/checklist/04_editor/editor_test.dart) | 9 | 9 | 100% |
| **5** | [PDF](file:///D:/FAU_App/DocumentApp/document_app/test/checklist/05_pdf/pdf_test.dart) | 10 | 10 | 100% |
| **6** | [Word (.docx)](file:///D:/FAU_App/DocumentApp/document_app/test/checklist/06_word/word_test.dart) | 10 | 10 | 100% |
| **7** | [Excel (.xlsx)](file:///D:/FAU_App/DocumentApp/document_app/test/checklist/07_excel/excel_test.dart) | 11 | 11 | 100% |
| **8** | [PowerPoint (.pptx)](file:///D:/FAU_App/DocumentApp/document_app/test/checklist/08_powerpoint/powerpoint_test.dart) | 8 | 8 | 100% |
| **9** | [Scanner](file:///D:/FAU_App/DocumentApp/document_app/test/checklist/09_scanner/scanner_test.dart) | 4 | 4 | 100% |
| **10** | [Settings](file:///D:/FAU_App/DocumentApp/document_app/test/checklist/10_settings/settings_test.dart) | 4 | 4 | 100% |
| **11** | [General](file:///D:/FAU_App/DocumentApp/document_app/test/checklist/11_general/general_test.dart) | 5 | 5 | 100% |
| **TỔNG CỘNG** | **11 Mục Toàn Diện** | **103** | **103** | **100%** |

---

## 🔍 2. Phân Tích Kỹ Thuật Từng Mục

### Mục 1: Home (12/12 cases)
- **Mục tiêu:** Kiểm tra vòng đời thư viện tài liệu, nạp 4 file Welcome (`.docx`, `.xlsx`, `.pptx`, `.pdf`), chuyển tab Gần đây/Yêu thích, lọc theo định dạng tệp, gắn sao, tìm kiếm tiếng Việt không dấu, chế độ chọn nhiều file và chuyển chế độ hiển thị danh sách / lưới.
- **Phương pháp:** Chạy trực tiếp qua `LocalDocumentLibrary` kết hợp Mock storage trên SQLite memory / temporary directory.

### Mục 2: Files (10/10 cases)
- **Mục tiêu:** Kiểm tra mở rộng danh sách menu tạo mới, nhập tệp sao chép vào sandbox không ảnh hưởng tệp gốc, chỉnh sửa tại chỗ (in-place) với fallback sao chép, sắp xếp danh sách theo tên/ngày/kích thước, tìm kiếm theo tên, thùng rác và khôi phục, đổi tên tệp an toàn.
- **Phương pháp:** Unit & integration test trên `SandboxFileService` và `LocalDocumentLibrary`.

### Mục 3: Tools (20/20 cases)
- **Mục tiêu:** Kiểm tra toàn bộ 10 công cụ tài liệu độc lập:
  1. Nối PDF: kiểm tra thứ tự và tổng số trang.
  2. Tách PDF: kiểm tra tách khoảng trang thành file con.
  3. Khoá PDF: kiểm tra bảo mật bằng mật khẩu mã hoá AES-256.
  4. Mở khoá PDF: kiểm tra xoá mật khẩu với mật khẩu đúng và chặn mật khẩu sai.
  5. PDF sang Ảnh: kiểm tra độ phân giải và định dạng PNG đầu ra.
  6. PDF sang Word: kiểm tra trích xuất cấu trúc văn bản sang DOCX.
  7. Word sang PDF: kiểm tra chuyển đổi không làm mất trang.
  8. Nén PDF: kiểm tra giảm dung lượng nhưng vẫn đọc được văn bản.
  9. Ảnh sang PDF: kiểm tra chuyển đổi danh sách ảnh sang các trang tài liệu PDF.
  10. Nén file (ZIP): kiểm tra đóng gói nén và giải nén bảo toàn dữ liệu.
- **Phương pháp:** Gọi thẳng vào các engine `OfflineDocumentToolService`, `Syncfusion PDF`, và `Archive`.

### Mục 4: Editor (9/9 cases)
- **Mục tiêu:** Kiểm tra cơ chế tự động lưu sau mỗi thao tác, Undo / Redo ngăn xếp trạng thái, Tìm kiếm và thay thế (hỗ trợ phân biệt hoa/thường), Thống kê số từ / ký tự / đoạn văn bản, Định dạng văn bản (In đậm, In nghiêng, Gạch chân), Chèn ngắt trang và xuất bản tệp tin.
- **Phương pháp:** Test mô hình trạng thái soạn thảo văn bản thông qua snapshot và command stack.

### Mục 5: PDF (10/10 cases)
- **Mục tiêu:** Kiểm tra tìm kiếm văn bản tiếng Việt có dấu và không dấu, Hệ thống chú thích (Highlight, Bút vẽ tự do, Khung chữ), Quản lý trang (Xoay trang, Xoá trang), Quản lý Bookmark, Trích xuất hình ảnh nhúng, Lưu tệp bảo toàn annotations, Flatten annotations và Redaction (xoá vĩnh viễn nội dung nhạy cảm).
- **Phương pháp:** Xử lý bằng `Syncfusion PDF` thuần Dart isolate, tương thích hoàn toàn với mọi test runner headless.

### Mục 6: Word (.docx) (10/10 cases)
- **Mục tiêu:** Kiểm tra cấu trúc văn bản phân cấp (H1, H2, H3), Bảng biểu (Thêm hàng, cột, gộp ô), Chèn hình ảnh thư viện, Thêm bình luận phản biện (Review comments), Tìm kiếm và thay thế đoạn văn, Bảo tồn toàn vẹn các part phức tạp (Header, Footer, SmartArt, Style định dạng gốc).
- **Phương pháp:** Thao tác trên `DocxDocument` và `OoxmlPackage`.

### Mục 7: Excel (.xlsx) (11/11 cases)
- **Mục tiêu:** Kiểm tra bộ tính toán công thức (SUM, AVERAGE, MIN, MAX, COUNT, IF, VLOOKUP, CONCATENATE), Mã lỗi chuẩn (#DIV/0!, #VALUE!, #NAME?, #CIRCULAR!), Quản lý Sheet (Thêm, Đổi tên, Xoá, Đổi thứ tự), Chèn/Xoá hàng và cột tự động cập nhật công thức, Định dạng số, Gộp ô, Định dạng màu ô, và hiệu năng tải bảng tính lớn 10.000 dòng × 20 cột dưới 1 giây.
- **Phương pháp:** Thao tác trên `SpreadsheetEngine`, `SpreadsheetModel`, và `LazyRowOffsets`.

### Mục 8: PowerPoint (.pptx) (8/8 cases)
- **Mục tiêu:** Kiểm tra hiển thị slide chuẩn, Sửa văn bản trong khung, Chèn 14 loại hình dạng hình học (Diamond, Star, Circle, Pentagon, Arrow,...), Chèn ảnh, Đổi màu nền slide, Sắp xếp thứ tự lớp hiển thị (Top/Bottom/Bring Forward/Send Backward), Nhân bản đối tượng toạ độ dịch chuyển, Thao tác slide (Thêm, Xoá, Nhân bản, Sắp xếp), và Bảo tồn hiệu ứng chuyển slide (`<p:transition>`).
- **Phương pháp:** Thao tác trên `PresentationDocument` và `PresentationSlides` / `PresentationVisuals`.

### Mục 9: Scanner (4/4 cases)
- **Mục tiêu:** Kiểm tra xử lý từ chối quyền máy ảnh an toàn có hướng dẫn, Bộ biến đổi hình ảnh `ScanImageTransformer` (Xoay 90/180/270 độ, Bộ lọc màu sang xám/đen trắng, Cắt xén tỉ lệ `cropBounds`), Dịch vụ ghép ảnh thành PDF nhiều trang `DefaultImageToPdfService`, và Huỷ bỏ giữa chừng không làm mất ảnh gốc trên đĩa.
- **Phương pháp:** Unit test trên `ScanImageTransformer` và `DefaultImageToPdfService` kết hợp mock exception permission.

### Mục 10: Settings (4/4 cases)
- **Mục tiêu:** Kiểm tra đổi ngôn ngữ Tiếng Việt ↔ Tiếng Anh áp dụng ngay lập tức cho toàn bộ các text keys, Công tắc hiển thị/ẩn đuôi tệp và hình thu nhỏ (thumbnail) ảnh hưởng đến logic định dạng hiển thị, Xác thực tính hợp lệ của các liên kết URL chính sách bảo mật / điều khoản sử dụng, và Thu thập giấy phép mã nguồn mở từ `LicenseRegistry`.
- **Phương pháp:** Thử nghiệm với `AppLocalizations`, Riverpod `StateProvider`, và `LicenseRegistry`.

### Mục 11: General (5/5 cases)
- **Mục tiêu:** Đo thời gian khởi động app & nạp thư viện (< 2.5s), Kiểm tra phòng chống lỗ hổng bảo mật (Tệp OOXML hỏng, Tấn công Zip-Slip / Path Traversal cố ý ghi tệp ra ngoài thư mục ứng dụng bị chặn bởi `CorruptFileFailure` và `PermissionFailure`), Kiểm tra quyền riêng tư (Log ứng dụng không bị rò rỉ nội dung tệp nhạy cảm), Kiểm tra cài đè nâng cấp không mất tệp người dùng, và Thẩm định tên/icon app không vi phạm thương hiệu bên thứ 3.
- **Phương pháp:** Tích hợp `SandboxFileService`, `OoxmlPackage`, và `runZoned` print tracking.

---

## ⚠️ 3. Danh Sách Các Giới Hạn Cần Thiết Bị Thật Hoặc Mock Bổ Sung

Mặc dù toàn bộ 103 test cases trong nhóm Auto đều đã được tự động hoá và PASS 100%, một số trường hợp cụ thể có các ràng buộc môi trường cần lưu ý:

| STT | Trường hợp | Lý do kỹ thuật / Ràng buộc | Giải pháp tự động hoá đã áp dụng |
|:---:|---|---|---|
| 1 | **Quyền máy ảnh thực tế** (Mục 9) | Test runner CI/CD chạy headless không có phần cứng Camera vật lý. | Sử dụng `FailingCameraScannerService` ném `PlatformException('PERMISSION_DENIED')` để kiểm tra luồng bắt lỗi và thông điệp hướng dẫn. |
| 2 | **Mở trình duyệt ngoài / Store** (Mục 10) | `url_launcher` gọi Intent hệ điều hành (Android Intent / iOS URL Scheme) cần thiết bị thật để mở Safari/Chrome. | Kiểm tra tính hợp lệ của schema `https://`, host và path của các URL chính sách, điều khoản và Play Store. |
| 3 | **Handoff / Share Sheet ngoài** (Mục 2, 10) | `share_plus` hiển thị hộp thoại chia sẻ native của hệ điều hành. | Kiểm tra dữ liệu URI và text payload chuyển giao qua `DocumentHandoff` mà không phụ thuộc vào native UI. |
| 4 | **Thời gian khởi động trên thiết bị yếu** (Mục 11) | Hiệu năng trên máy tính phát triển (Dev PC) đạt < 0.2s, nhưng trên máy điện thoại cấu hình thấp (Android Go / RAM 2GB) cần đo thêm bằng Firebase Test Lab. | Thiết lập ngưỡng chặn trần 2.5s (2500ms) trong script đo lường tự động. |
