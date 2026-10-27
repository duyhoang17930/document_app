# TASK 03.9 — OFFICE TO PDF REMAINING FIDELITY FIXES

Bạn là Senior OOXML Engineer, PDF Rendering Engineer và Flutter Engineer.

Dự án: DocumentApp.

## CONTEXT

TASK 03.4 đã thực hiện:

- XLSX: 9/9 fixture export thành công.
- PPTX: 7/7 fixture export thành công.
- Đã sửa chart metadata/parser và NaN zero-size placeholders.
- PDF validity/source integrity tests pass.

Nhưng vẫn có giới hạn:

- PPTX business-productivity text extraction coverage khoảng 85.71%.
- PPTX event-celebration khoảng 97.02%.
- Chưa có Office/LibreOffice pixel reference.
- XLSX print area, page break, fit-to-page chưa được kiểm chứng đầy đủ.
- Chart/shape visual fidelity còn mang tính xấp xỉ.

Hãy đọc báo cáo TASK 03.4 để xác minh lại toàn bộ con số và kết luận.

## MỤC TIÊU

Giải quyết các sai lệch fidelity có bằng chứng, đặc biệt là nội dung có nguy cơ bị mất hoặc hiển thị sai.

Không chạy lại một task audit chung mà không có mục tiêu.

## PHASE 1 — REPRODUCE

Kiểm tra 2 PPTX còn partial text coverage.

Truy vết từng missing token:

Source slide XML
→ Parser/model
→ Visual objects
→ PDF drawing
→ PDF text extraction.

Phân loại:

- Thực sự mất text.
- Text bị clipping.
- Text rasterized thành image.
- Extractor không đọc được dù text hiển thị đúng.
- Token không phải nội dung nhìn thấy.
- Sai Unicode/font mapping.

Không sửa mù quáng chỉ để tăng coverage metric.

## PHASE 2 — VISUAL REFERENCE

Tạo PDF reference độc lập bằng Microsoft Office hoặc LibreOffice nếu môi trường có thể thiết lập hợp lệ.

Nếu môi trường không có renderer:

- Không tự tạo reference từ exporter của DocumentApp.
- Không báo visual parity.
- Tối thiểu kiểm tra source geometry/semantic.
- Ghi rõ BLOCKED.

So sánh:
- Slide/page count.
- Text positions.
- Image positions.
- Shapes.
- Charts.
- Fonts.
- Text clipping.
- XLSX print area.
- Paper size.
- Page breaks.
- Margins.

## PHASE 3 — TARGETED FIXES

Ưu tiên:

1. Missing content.
2. Incorrect values.
3. Wrong pages/slides.
4. Text clipping.
5. Print/page geometry.
6. Chart labels/data.
7. Shapes and fonts.
8. Performance.

Không biến unsupported chart thành chart sai số liệu.

Không rasterize toàn bộ slide trừ khi có lý do và policy rõ ràng.

Không sao chép code thư viện GPL/AGPL không tương thích.

## PHASE 4 — TESTS

- 9 XLSX fixtures từ TASK 03.4.
- 7 PPTX fixtures từ TASK 03.4.
- Missing-token investigations.
- Pixel comparison nếu reference có.
- Semantic content checks.
- Chart data correctness.
- Source immutability.
- PDF validity.
- Cancellation.
- Memory/performance.
- Android integration nếu khả thi.

Chạy flutter analyze, focused tests và git diff --check.

## STRICT SCOPE

Chỉ sửa Office → PDF pipeline thực sự liên quan.

Không sửa DOCX editor, PDF → Word, OCR, Sign, Print UI hoặc Home.

Không Git reset/clean/checkout.
Không xóa dirty changes.
Không nâng SDK vô cớ.

## REPORT

Tạo:

docs/reports/documentapp_task_03_9_office_fidelity.md

Báo cáo:

1. Hai PPTX missing-token root causes.
2. Có mất nội dung thực sự hay không.
3. XLSX print fidelity.
4. Charts/shapes fidelity.
5. Baseline vs after.
6. Reference renderer status.
7. Fixes.
8. Tests.
9. Remaining unsupported features.

ACCEPTANCE:

Không còn lỗi mất/sai nội dung đã được xác minh trong corpus; mọi giới hạn fidelity còn lại được ghi rõ và không bị tuyên bố đã giải quyết khi thiếu bằng chứng.

Sau TASK này dừng lại.
# TASK 03.10 — PDF TO WORD ROUND-TRIP, SCIENTIFIC CONTENT & MATH FIDELITY

Bạn là Senior PDF Engineer, OOXML Engineer, Rich Text Editor Engineer và Mobile QA Engineer.

Dự án: DocumentApp.

## CONTEXT

TASK 03.5 đã:

- Giữ Unicode toán học dưới dạng editable text.
- Giữ ảnh trang PDF khi OCR không khả dụng/rỗng.
- Có fallback cho một số OCR math confidence thấp.
- Sửa Windows PDFium test harness.
- Focused PDF → Word tests: 27 passed, 2 skipped.
- Không tự sinh OMML khi thiếu cấu trúc semantic.

Các giới hạn đã ghi nhận:

- Browser editor round-trip chưa được kiểm chứng vì thiếu @playwright/test.
- Chưa hoàn thành Android/iOS runtime verification riêng.
- Fraction/root/matrix OMML chưa hỗ trợ.
- Chưa có Word/LibreOffice visual comparison đáng tin cậy.

Đọc báo cáo TASK 03.5 trước khi làm.

## MỤC TIÊU

Kiểm tra end-to-end:

PDF
→ Convert to DOCX
→ Open in DocumentApp Word Editor
→ Edit
→ Save
→ Close
→ Reopen
→ Validate content.

Ưu tiên xác minh dữ liệu đúng trước khi mở rộng engine.

## PHASE 1 — RESTORE TEST ENVIRONMENT

Kiểm tra thiếu @playwright/test và nguyên nhân thực tế.

Nếu dự án đã có browser test setup hợp lệ, khôi phục dependency và chạy test theo cách tương thích.

Không thêm dependency vào production Flutter chỉ để chạy test.

Nếu không thể thiết lập browser môi trường hiện tại, ghi rõ BLOCKED.

## PHASE 2 — DOCUMENT FIDELITY

Kiểm tra:

- English text.
- Vietnamese.
- Unicode.
- Greek/math symbols.
- Tables.
- Images.
- Headers/footers.
- Two-column articles.
- Rotated pages.
- Scanned PDF.
- PDF mixed text/images.
- Paragraph/line break.
- DOCX OOXML validity.
- Word editing.
- Save/Reopen.

Không chỉ kiểm tra DOCX ZIP hợp lệ mà phải xác nhận editor mở và sử dụng được.

## PHASE 3 — MATHEMATICAL DOCUMENTS

Tạo corpus có ground truth cho:

- Greek symbols.
- Superscripts/subscripts.
- Fractions.
- Integrals.
- Summation.
- Roots.
- Matrices.
- Limits.
- Scientific units.
- Chemistry notation.
- Inline/display equations.
- Scanned scientific pages.

Phân loại kết quả:

A. Correct editable Unicode text.
B. Correct editable OMML equation.
C. Preserved image fallback.
D. Incorrect or missing content.

Chỉ ghi B nếu DOCX thực sự chứa cấu trúc m:oMath/m:oMathPara hợp lệ và đã kiểm chứng.

## PHASE 4 — EQUATION RESEARCH

Nếu corpus chỉ ra vấn đề thực tế, nghiên cứu:

- Equation region detection.
- MathML/LaTeX intermediate representation.
- OMML serialization.
- Offline formula recognition.
- Image fallback theo vùng công thức.
- Các hướng tham khảo từ Marker, MinerU, pix2tex, pdf2docx.

Không tự tích hợp ML model lớn vào app.

Không tự suy ra fraction/matrix từ Unicode bounding boxes khi không có confidence đáng tin cậy.

Nếu chưa thể hỗ trợ editable equations an toàn, bảo toàn công thức dưới dạng ảnh và ghi rõ giới hạn.

Không biến toàn bộ trang text thành ảnh nếu có thể giữ text editable an toàn.

## PHASE 5 — EDITOR ROUND-TRIP

Kiểm tra:

1. DOCX converted opens successfully.
2. Text editable.
3. Tables survive save/reopen.
4. Embedded images survive save/reopen.
5. Unicode remains correct.
6. Math image fallback remains visible.
7. No broken relationships.
8. No corrupted DOCX.
9. Word → PDF print/export sau round-trip nếu có.
10. No source mutation.
11. No silent data loss.

Nếu SuperDoc không hỗ trợ một cấu trúc OOXML, phải phân biệt limitation của editor với lỗi converter.

## PHASE 6 — RUNTIME

Chạy:

- Focused PDF → Word tests.
- Browser round-trip tests.
- Android emulator conversion + editor tests.
- iOS tests nếu có môi trường.
- Word-compatible renderer validation nếu khả thi.
- Performance/memory benchmark.
- flutter analyze --no-pub.
- git diff --check.

Không tuyên bố Android/iOS pass nếu chỉ chạy host tests.

## STRICT SCOPE

Chỉ sửa PDF → Word integration, validation và các lỗi fidelity đã xác minh.

Không viết lại document editor.
Không sửa Word Image Resize từ TASK 03.8.
Không thay XLSX/PPTX, Scan/OCR core, Sign, Print hay Home.

Không Git reset/clean/checkout.
Không xóa dirty changes.
Không thêm cloud OCR.

## REPORT

Tạo:

docs/reports/documentapp_task_03_10_pdf_word_e2e.md

Báo cáo:

1. Round-trip status.
2. Browser environment status.
3. Android/iOS verification.
4. Text/table/image fidelity.
5. Math Unicode fidelity.
6. OMML support status.
7. Image fallback quality.
8. Save/Reopen integrity.
9. Performance.
10. Known limitations.

ACCEPTANCE:

DOCX chuyển từ PDF mở được, chỉnh sửa/lưu/mở lại không mất nội dung đã hỗ trợ; công thức và ký hiệu đặc biệt không bị biến đổi âm thầm.

Sau TASK này dừng lại.
# TASK 03.11 — SCAN & OCR REMAINING QUALITY GAPS

Bạn là Senior Flutter Engineer, OCR Engineer, Computer Vision Engineer và Mobile QA Engineer.

Dự án: DocumentApp.

## CONTEXT

TASK 03.3 đã tối ưu Scan Document và Recognize Text:

- English-first OCR.
- Vietnamese là tùy chọn.
- Android Tesseract/hOCR.
- Searchable PDF theo bounding boxes khi có dữ liệu phù hợp.
- Fallback cho trang scan khó.
- Scanner image transformation và cleanup.

Những vấn đề chưa hoàn thiện:

1. Reading order trên tài liệu hai cột.
2. iOS searchable PDF khi OCR không cung cấp word boxes.
3. Scanned scientific/math documents.
4. Thử nghiệm trên camera/device thật.
5. Low-end memory/performance.

Hãy đọc báo cáo TASK 03.3, xác minh source hiện tại và không coi những hạn chế này là đã sửa.

## PHASE 1 — REPRODUCE

Tạo corpus:

- English single-column.
- English two-column.
- Two-column scientific article.
- Mixed English/Vietnamese.
- Skewed scan.
- Shadow.
- Low contrast.
- Small text.
- Tables.
- Formula-heavy pages.
- Portrait/landscape.
- Camera-captured documents.

Đo baseline:

- CER/WER.
- Reading order.
- Bounding-box correctness.
- Searchable PDF accuracy.
- Conversion time.
- Peak memory nếu đo được.

## PHASE 2 — TWO-COLUMN OCR

Tìm nguyên nhân sai thứ tự đọc.

Nghiên cứu:

- Page segmentation.
- Projection profiles.
- XY-cut.
- Column detection.
- hOCR block hierarchy.
- Tesseract PSM.
- Reading-order reconstruction.

Không tự nối dòng cột trái và cột phải theo tọa độ Y toàn trang nếu làm sai văn bản.

Chỉ thêm thuật toán có improvement đo được trên corpus.

Đặc biệt không làm xấu single-column OCR.

## PHASE 3 — IOS SEARCHABLE PDF

Kiểm tra thực tế:

- iOS native OCR output.
- Word/line bounding boxes.
- Coordinate transforms.
- Image orientation.
- Text overlay.
- Search/copy.
- Save/Reopen.

Nếu iOS chỉ trả plain text, không được tự đặt invisible text vào bounding boxes giả.

Chỉ phát hành searchable PDF nếu có geometry đủ tin cậy.

Nếu chưa có, giữ image PDF và text companion output theo policy hiện tại.

Không bắt buộc tích hợp engine OCR mới nếu không có bằng chứng khả thi.

## PHASE 4 — SCIENTIFIC OCR SAFETY

Kiểm tra:

- Greek symbols.
- Superscripts/subscripts.
- Fractions.
- Inline formulas.
- Mixed text/math.
- Chemical formulas.

Không tự đoán sai công thức.

Ưu tiên giữ ảnh gốc và nội dung OCR riêng khi confidence không đủ.

Không tích hợp math ML model lớn nếu chưa benchmark mobile.

## PHASE 5 — REAL DEVICE & PERFORMANCE

Nếu có thiết bị:

- Android camera scanner.
- Android OCR.
- iOS scanner/OCR.
- Low-memory testing.
- 10/30/50-page documents.
- Cancellation.
- Timeout.
- Temp cleanup.
- App restart.
- Searchable PDF reopening.

Nếu không có thiết bị thật, ghi NOT TESTED.

Không dùng emulator success để tuyên bố camera thực đã pass.

## PHASE 6 — REGRESSION

Chạy:

- English OCR corpus.
- Vietnamese fixtures.
- Two-column fixtures.
- Searchable PDF tests.
- No-op image preservation.
- Scanner edit operations.
- PDF source/outputs validation.
- flutter analyze --no-pub.
- git diff --check.

Tách rõ benchmark baseline và after, không dùng một lượt chạy để tuyên bố speedup chắc chắn.

## STRICT SCOPE

Chỉ sửa Scanner/OCR và searchable PDF integration.

Không sửa PDF → Word, Office conversion, Print, Sign, Word editor, Home hoặc navigation.

Không Git reset/clean/checkout.
Không xóa dirty changes.
Không cloud OCR hoặc gửi tài liệu người dùng lên mạng.

## REPORT

Tạo:

docs/reports/documentapp_task_03_11_scan_ocr_final.md

Báo cáo:

1. Two-column root cause.
2. Before/after CER/WER.
3. Searchable PDF on Android.
4. Searchable PDF on iOS.
5. Math/scientific content handling.
6. Camera/device verification.
7. Memory/performance.
8. Tests.
9. Known limitations.

ACCEPTANCE:

OCR hai cột được cải thiện bằng bằng chứng, không regression ở single-column; searchable PDF chỉ được tạo khi tọa độ văn bản đáng tin cậy.

Sau TASK 03.11 dừng lại.
# TASK 03.12 — FINAL 17 TOOLS END-TO-END QUALITY ASSURANCE

Bạn là Principal Flutter Engineer, QA Automation Architect, PDF/Office Engineer, Mobile Performance Engineer và Release Engineer.

Dự án: DocumentApp — Flutter, Android/iOS, offline-first, global-ready.

## OBJECTIVE

Đây là vòng kiểm thử tổng thể cuối cùng sau các TASK 03.1–03.11.

Phải kiểm tra toàn bộ 17 Tools, các luồng Save/Preview/Open/Share/Print và khả năng tương thích Android/iOS.

Không mặc định các task trước hoàn toàn chính xác.

Không chỉ chạy unit tests.

Không chỉ kiểm tra nút bấm.

Phải xác minh tài liệu đầu ra thực sự có nội dung đúng, hợp lệ và sử dụng được.

## PHASE 1 — SOURCE & REPORT REVIEW

Đọc:

- AGENTS.md nếu có.
- Full Tools Audit.
- TASK 03.1 PDF → Image.
- TASK 03.2 Images → PDF.
- TASK 03.3 Scanner/OCR.
- TASK 03.4 Office → PDF.
- TASK 03.5 PDF → Word.
- TASK 03.6 Sign.
- TASK 03.7 Print.
- TASK 03.8 Word Image Resize.
- TASK 03.9 Office Fidelity.
- TASK 03.10 PDF → Word E2E.
- TASK 03.11 Scanner/OCR.
- Home/navigation bug-fix reports nếu có.

Kiểm tra Git status và source thực tế.

Không giả định báo cáo cũ vẫn đúng nếu implementation đã thay đổi.

## PHASE 2 — ALL 17 TOOLS INVENTORY

Kiểm tra đúng 17 công cụ:

### CONVERSION

1. Word → PDF.
2. Excel → PDF.
3. Slides/PowerPoint → PDF.
4. PDF → Word.
5. PDF → Image.
6. Images → PDF.

### PDF TOOLS

7. Scan Document.
8. Annotate PDF.
9. Sign PDF.
10. Merge PDF.
11. Split PDF.
12. Lock PDF.
13. Unlock PDF.

### OTHER TOOLS

14. Print.
15. Share.
16. Compress Files (ZIP).
17. Recognize Text / OCR.

Tên và entry point phải được xác minh từ tool registry thực tế.

Compress Files hiện là ZIP compression, không được nhầm thành PDF size compression.

Sign hình ảnh không phải PKI digital signature.

## PHASE 3 — COMMON TEST MATRIX

Với từng tool:

- Tool button opens correct workflow.
- Valid input.
- Invalid input.
- Unsupported format.
- Corrupted input.
- Empty input.
- Password-protected input nếu liên quan.
- Small file.
- Large file.
- Multi-page/multi-file.
- Progress.
- Cancel.
- Retry.
- Output validation.
- Preview.
- Save.
- Save As nếu hỗ trợ.
- Open output.
- Share.
- Print nếu hỗ trợ.
- Reopen after restart.
- Source immutability.
- Temp cleanup.
- Memory/performance.
- No duplicate output.
- No silent content loss.
- User-friendly error handling.

Không áp dụng một test không có ý nghĩa cho tool chỉ để đủ số lượng.

Ghi NOT APPLICABLE có lý do.

## PHASE 4 — CONTENT CORRECTNESS

### Word → PDF

- Text.
- Tables.
- Images.
- Fonts.
- Multiple pages.
- Unicode.
- Changed document snapshot.
- Cached PDF correctness.
- Print output correctness.

### Excel → PDF

- Cell content.
- Values.
- Charts.
- Sheet order.
- Print areas.
- Page breaks.
- Portrait/landscape.
- Unicode.
- No missing data.

### Slides → PDF

- Slide count.
- Text completeness.
- Shapes.
- Images.
- Charts.
- Slide dimensions.
- Fonts.
- No NaN/crash.
- Known fidelity fixtures.

### PDF → Word

- Editable text.
- Tables.
- Images.
- Unicode.
- Math symbols.
- Image fallback.
- Valid DOCX.
- Open/Edit/Save/Reopen.

### PDF → Image

- Aspect ratio.
- Orientation.
- DPI.
- Multiple pages.
- Image quality.
- Correct page order.
- File output limits.

### Images → PDF

- JPEG/PNG.
- EXIF orientation.
- Alpha.
- Multiple images.
- Page fitting.
- Source immutability.
- Output memory usage.

## PHASE 5 — PDF TOOLS VALIDATION

### Scan Document

- Camera.
- Review.
- Crop/Rotate.
- Grayscale.
- Save.
- Cancel.
- Cleanup.

### Annotate PDF

- Text/highlight/drawing annotations hiện hỗ trợ.
- Correct coordinates.
- Page rotation.
- Save/Reopen.
- Preserve original content.

### Sign PDF

- Signature placement.
- Zoom.
- Rotation.
- Save/Reopen.
- No distortion.
- Correct signature semantics.

### Merge PDF

- Input order.
- Page count.
- Page orientation.
- Protected/corrupt input.
- No missing pages.

### Split PDF

- Correct page ranges.
- Multiple outputs.
- Page count.
- File naming.
- Cancellation.

### Lock PDF

- Password required.
- Correct encryption.
- Reopen using password.
- Wrong password rejected.
- No plaintext leak.

### Unlock PDF

- Correct password.
- Wrong password.
- Result opens without password.
- Source still protected.
- Output validity.

Không nhầm encrypt/decrypt với file corruption.

## PHASE 6 — OTHER TOOLS

### Print

- Print from file viewer.
- Print from Tools.
- Print from conversion result.
- Correct document target.
- No stale output.
- Native print dialog boundary.
- UI consistency.

### Share

- Correct MIME.
- Correct file.
- Correct filename.
- Permission/access.
- No temp-file disappearance before share.
- Android/iOS share sheet if testable.

### Compress Files

- ZIP valid.
- Correct file count.
- Filenames preserved.
- Nested files.
- Unicode filenames.
- Extraction verification.
- Compression ratio measured.
- No source modification.

### Recognize Text

- English OCR.
- Vietnamese selected OCR.
- Two-column.
- Scanned PDF.
- Text extraction.
- Searchable PDF accuracy when supported.
- Confidence/limitations.

## PHASE 7 — CROSS-TOOL WORKFLOWS

Bắt buộc test các chuỗi:

1. Create Word → Save → Word to PDF → Open PDF → Print.
2. PDF → Word → Open DOCX → Edit → Save → Print.
3. Create Excel → Excel to PDF → Preview/Share.
4. Create PPTX → Slides to PDF → Preview.
5. Scan → PDF → OCR → Save.
6. Images → PDF → Annotate → Sign → Save.
7. Merge PDF → Split PDF.
8. Lock PDF → Unlock PDF.
9. Word image resize → Save → Reopen → Word to PDF.
10. Tool output → Home Recent Documents auto-refresh.
11. Tool usage → Home Recent Tools auto-refresh.
12. Save As → output appears exactly once.
13. Print from Tools vs open-file Print.
14. Share output → correct file and MIME.

Kiểm tra Back navigation và unsaved changes.

Không chấp nhận workflow pass nếu output sai hoặc không thể mở lại.

## PHASE 8 — UI & STATE REGRESSION

Kiểm tra:

- Home Quick Actions.
- Recent Documents.
- Recent Tools.
- Document first-page previews.
- Settings preview style.
- File picker.
- Tool input.
- Tool progress.
- Tool result.
- Save/Cancel.
- Bottom Navigation.
- IndexedStack state.
- Scroll position.
- Favorites.
- Search.
- Sort.
- Empty states.
- Permission flow.

Không redesign UI.

Chỉ sửa regression được xác minh.

## PHASE 9 — PERFORMANCE

Benchmark trên Android Profile khi có điều kiện:

- Cold start.
- Warm navigation.
- Tool input loading.
- Conversion time.
- Output validation.
- Memory usage.
- Cache behavior.
- Large documents.
- Concurrent operation handling.
- Cancellation responsiveness.

Ưu tiên median/p95 nếu có đủ mẫu.

Không so sánh Profile với Debug như cùng điều kiện.

Không tuyên bố low-end device pass nếu không có thiết bị thực.

Không giảm chất lượng xuất file để tăng tốc nếu không được đánh giá rõ.

## PHASE 10 — PLATFORM & LICENSE REVIEW

Kiểm tra:

- Android.
- iOS nếu build/runtime available.
- Native PDFium.
- OCR models.
- Scanner plugins.
- File picker.
- Printing.
- Share permissions.
- Storage access.
- Package license obligations.
- SuperDoc licensing obligations.
- Syncfusion commercial entitlement.
- Bundled fonts/assets.
- No unintended network requests.

Không kết luận license/compliance hoàn tất chỉ dựa vào app build thành công.

Nếu vấn đề cần xác nhận pháp lý hoặc entitlement, ghi RELEASE BLOCKER và hành động cần thực hiện.

## PHASE 11 — AUTOMATED VERIFICATION

Chạy:

- dart format --output=none --set-exit-if-changed trên scope thích hợp.
- flutter analyze --no-pub.
- Full test suite nếu môi trường cho phép.
- Focused tests cho 17 tools.
- Android integration tests.
- Android Profile benchmarks.
- iOS tests nếu có runtime.
- PDF validation.
- DOCX OOXML validation.
- XLSX/PPTX input integrity.
- ZIP extraction verification.
- git diff --check.

Tuyệt đối không sửa hoặc xóa tests chỉ để có kết quả xanh.

Báo cáo:
- Passed.
- Failed.
- Skipped.
- Blocked.
- Not tested.

Phân biệt known failure với new regression.

## PHASE 12 — ISSUE TRIAGE & TARGETED FIX

Nếu phát hiện lỗi:

1. Reproduce.
2. Identify root cause.
3. Classify severity.
4. Fix only if safe and within scope.
5. Add regression test.
6. Re-run affected workflow.
7. Re-run shared dependency tests.
8. Document remaining issues.

Không refactor toàn bộ engine trong giai đoạn QA.

Nếu lỗi cần thiết kế engine mới hoặc thay đổi kiến trúc lớn, đánh dấu BLOCKED/RELEASE BLOCKER và lập task riêng thay vì làm vội.

## PHASE 13 — RELEASE READINESS

Phân loại:

P0 — App crashes/data loss/security/privacy issue.

P1 — Core tool broken, wrong output, serious content loss.

P2 — Noticeable fidelity/performance/UI issue.

P3 — Minor cosmetic/edge case.

Tạo decision:

- READY.
- READY WITH DOCUMENTED LIMITATIONS.
- NOT READY.

Không tuyên bố READY nếu còn P0/P1 chưa được xử lý hoặc chưa xác minh các luồng phát hành quan trọng.

Phân biệt:
- Code verified.
- Automated tests verified.
- Android runtime verified.
- iOS runtime verified.
- Real-device verified.
- External editor/Office fidelity verified.

## PHASE 14 — FINAL REPORT

Tạo:

docs/reports/documentapp_final_17_tools_qa_report.md

Bắt buộc có:

1. Executive summary.
2. 17 Tools status matrix.
3. Per-tool test results.
4. Output content correctness.
5. Cross-tool workflows.
6. UI/navigation regression.
7. Android verification.
8. iOS verification.
9. Performance.
10. Memory.
11. Security/privacy.
12. License/dependency review.
13. Files changed.
14. All tests pass/fail/skipped/blocked.
15. Outstanding bugs.
16. P0/P1/P2/P3 priority.
17. Release readiness decision.
18. Recommended next actions.

Ngoài ra tạo:

docs/reports/documentapp_final_release_checklist.md

Checklist phải cho biết chính xác còn việc gì trước khi đưa app lên Google Play hoặc App Store.

## STRICT RULES

Không Git reset/clean/checkout.
Không xóa dirty changes.
Không sửa golden/test để che lỗi.
Không tự nâng Flutter SDK.
Không thay dependency lớn nếu thiếu chứng cứ.
Không gửi tài liệu riêng tư lên cloud.
Không tuyên bố hỗ trợ những feature chưa được xác minh.
Không coi export success đồng nghĩa layout fidelity.
Không coi file ZIP hợp lệ đồng nghĩa DOCX chỉnh sửa tốt.
Không coi Android emulator pass đồng nghĩa iOS hoặc real-device pass.

## FINAL ACCEPTANCE

Toàn bộ 17 Tools phải có trạng thái kiểm thử rõ ràng và có bằng chứng.

Các tool quan trọng phải được kiểm tra từ nút bấm → đầu vào → xử lý → output → Save → Reopen.

Không được còn lỗi P0/P1 chưa giải quyết mà vẫn báo READY.

Hãy thực hiện kiểm thử tổng thể, sửa những regression nhỏ và an toàn, lập báo cáo đầy đủ.

Đây là TASK cuối cùng. Sau đó dừng lại và gửi toàn bộ báo cáo để tôi review.

## FINAL QA UPDATE — 2026-10-27

- Full Flutter suite: 712 passed, 24 skipped, 0 failed (736 actual test cases).
- All 59 failures from the initial full-suite run were resolved and verified by the final run.
- The earlier JSON report had 939 `testDone` events because it included 203 hidden runner/lifecycle results; the initial run had 653 passed, 24 skipped, and 59 failed actual cases.
- Release status remains NOT READY until the licensing, physical-device, iOS, and independent Office-fidelity gates above are complete.
- See `docs/reports/documentapp_final_17_tools_qa_report.md` and `docs/reports/documentapp_final_release_checklist.md` for current evidence and remaining actions.
