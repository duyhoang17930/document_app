# Bộ Kiểm Thử Tự Động Hoá (Automated Test Suite)

Bộ test này hiện thực hoá toàn bộ các test case thuộc nhóm **"🤖 Auto"** được định nghĩa trong tài liệu checklist chất lượng (`.claude-local/checklist-auto-manual.md`), bao gồm 11 danh mục tính năng cốt lõi của ứng dụng DocumentApp.

---

## 📁 Cấu Trúc Thư Mục

```text
test/checklist/
├── test_fixtures/                 # Dữ liệu mẫu (PDF, DOCX, XLSX, PPTX, corrupted ZIP, ảnh) & Mock storage
│   ├── test_fixtures.dart         # ChecklistTestFixtures sinh dữ liệu chuẩn OOXML & PDF
│   └── test_helpers.dart          # Helper cấu hình môi trường test, mock path_provider & database
├── 01_home/
│   └── home_test.dart             # 12 cases: Welcome files, Gần đây/Yêu thích, Gắn sao, Thùng rác, Khôi phục, Đổi tên...
├── 02_files/
│   └── files_test.dart            # 10 cases: Sắp xếp tên/ngày/cỡ, Tìm kiếm, Xoá vĩnh viễn, Chia sẻ, Handoff...
├── 03_tools/
│   └── tools_test.dart            # 20 cases: Nối PDF, Tách PDF, Khoá PDF, Mở khoá, PDF sang Ảnh/Word, Nén file...
├── 04_editor/
│   └── editor_test.dart           # 9 cases: Tự lưu, Undo/Redo, Tìm/thay thế, Đếm từ/ký tự, Định dạng chữ...
├── 05_pdf/
│   └── pdf_test.dart              # 10 cases: Tìm chữ tiếng Việt, Highlight/Vẽ/Text, Bookmark, Xoay/Xoá trang, Trích xuất ảnh...
├── 06_word/
│   └── word_test.dart             # 10 cases: Tiêu đề H1-H3, Bảng biểu, Chèn ảnh, Bình luận, Tìm/thay thế, Bảo tồn định dạng...
├── 07_excel/
│   └── excel_test.dart            # 11 cases: Công thức SUM/AVERAGE/IF/VLOOKUP, Mã lỗi #DIV/0!, Sheet CRUD, File lớn 10.000 dòng...
├── 08_powerpoint/
│   └── powerpoint_test.dart       # 8 cases: 14 hình dạng, Chèn ảnh, Đổi màu nền, Lớp z-order, Nhân bản đối tượng, Chuyển slide...
├── 09_scanner/
│   └── scanner_test.dart          # 4 cases: Xử lý từ chối camera, Cắt/xoay/đen trắng, Xuất PDF nhiều trang, Huỷ an toàn...
├── 10_settings/
│   └── settings_test.dart         # 4 cases: Đổi ngôn ngữ VI/EN, Hiện/ẩn đuôi file & thumbnail, URL chính sách, Giấy phép...
├── 11_general/
│   └── general_test.dart          # 5 cases: Thời gian khởi động < 2.5s, Bảo mật ZIP-slip/file hỏng, Riêng tư không lộ log...
├── README.md                      # Hướng dẫn chạy test
└── coverage.md                    # Báo cáo tỷ lệ bao phủ và phân loại tự động hoá
```

---

## 🚀 Hướng Dẫn Chạy Test

### 1. Chạy Toàn Bộ Test Suite
Để thực thi toàn bộ 103 test cases trong thư mục checklist:
```powershell
flutter test test/checklist/
```

### 2. Chạy Riêng Từng Mục (1 đến 11)

- **Mục 1: Home (12 cases)**
  ```powershell
  flutter test test/checklist/01_home/home_test.dart
  ```

- **Mục 2: Files (10 cases)**
  ```powershell
  flutter test test/checklist/02_files/files_test.dart
  ```

- **Mục 3: Tools (20 cases)**
  ```powershell
  flutter test test/checklist/03_tools/tools_test.dart
  ```

- **Mục 4: Editor (9 cases)**
  ```powershell
  flutter test test/checklist/04_editor/editor_test.dart
  ```

- **Mục 5: PDF (10 cases)**
  ```powershell
  flutter test test/checklist/05_pdf/pdf_test.dart
  ```

- **Mục 6: Word (10 cases)**
  ```powershell
  flutter test test/checklist/06_word/word_test.dart
  ```

- **Mục 7: Excel (11 cases)**
  ```powershell
  flutter test test/checklist/07_excel/excel_test.dart
  ```

- **Mục 8: PowerPoint (8 cases)**
  ```powershell
  flutter test test/checklist/08_powerpoint/powerpoint_test.dart
  ```

- **Mục 9: Scanner (4 cases)**
  ```powershell
  flutter test test/checklist/09_scanner/scanner_test.dart
  ```

- **Mục 10: Settings (4 cases)**
  ```powershell
  flutter test test/checklist/10_settings/settings_test.dart
  ```

- **Mục 11: General (5 cases)**
  ```powershell
  flutter test test/checklist/11_general/general_test.dart
  ```

---

## 🛠️ Quy Chuẩn Mã Kiểm Thử
1. **Quy tắc đặt tên:** `test_<mục>_<mô tả ngắn>` hoặc `test_<mục>_p0_<mô tả ngắn>`.
2. **Comment trích dẫn:** Mỗi test case đều có comment trích dẫn dòng checklist tương ứng:
   ```dart
   // Checklist 3: "Khoá PDF: nhập mật khẩu → mở file kết quả phải hỏi mật khẩu"
   test('test_03_p0_lock_pdf_password_protection', () async { ... });
   ```
3. **Ưu tiên [P0]:** Các ca kiểm thử quan trọng nhất luôn được đặt lên đầu trong từng test suite.
