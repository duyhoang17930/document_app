# DocumentApp — Document Scanner & OCR Optimization

## 1. Executive Summary

Task 03.3 đã audit và tối ưu đúng phạm vi Scan Document, Recognize Text và searchable PDF. Giải pháp vẫn **offline-first**, không thêm cloud API, không đổi OCR engine, không thêm package và không thay model đã bundle.

Kết quả chính trên Android Profile emulator:

- English trở thành ngôn ngữ OCR mặc định; Vietnamese và English + Vietnamese vẫn chọn được.
- English corpus 13 trang: CER **12.61% → 4.48%**, WER **13.02% → 5.92%**.
- Trang shadow thất bại hoàn toàn trước sửa: CER/WER **100%/100% → 0%/0%**.
- Vietnamese khi chọn `vie`: CER/WER giữ **0%/0%** trên hai fixture Vietnamese/mixed.
- Searchable PDF extraction: CER **58.33% → 0%**; 100% text element center nằm trong OCR word/line box ở fixture đo.
- Born-digital PDF đủ text được giữ nguyên bytes/vector và không rasterize.
- Batch PDF scan 3 trang giữ thứ tự `[0, 1, 2]`, CER **0.33%**.
- Final Android Profile suite pass. Focused regression: **24 passed**.

Không có tuyên bố đã kiểm thử camera thật: emulator không cung cấp một cảnh camera vật lý có thể dùng để đo corner/perspective accuracy. Phần scanner native được audit từ source và phần chất lượng OCR được kiểm tra bằng fixture camera/scan tổng hợp.

## 2. Current Scan Architecture

Luồng thực tế sau audit:

```text
Tools/FAB/Word image
  → CunningScannerService
  → cunning_document_scanner 3.0.3
  → Android: ML Kit GMS Document Scanner (full mode), custom fallback
     iOS: VisionKit VNDocumentCameraViewController
  → app-owned temporary copies
  → ScanReviewPage
  → crop / rotate / grayscale / reorder
  → PDF hoặc OCR
```

Android full mode có capture/gallery, corner detection, perspective/crop và filter UI. Custom Android fallback có quad chỉnh tay và perspective transform, nhưng source fallback không có automatic corner detector thực sự. iOS dùng VisionKit và cropper perspective. Plugin không cung cấp curved book-page dewarping.

Review trong app hỗ trợ reorder, crop hình chữ nhật, rotate và grayscale. Trang không chỉnh sửa nay giữ nguyên encoded bytes; trang có chỉnh sửa được transform trên isolate. Preview dùng ảnh tối đa 240 px thay vì giữ PNG full-resolution.

Ownership temporary:

- Output plugin được copy vào direct child `document-app-scan-*` của system temp.
- Scanner calls được serialize để `cleanCache()` toàn cục không race.
- Giới hạn 64 MiB/trang, 512 MiB encoded source, 40 MP/trang và 120 MP/batch.
- Recursive delete chỉ chạy với direct child đúng namespace, không follow symlink.
- Dispose khi rời review hoặc khi context unmount; orphan quá 24 giờ được scavenger dọn best-effort.

## 3. Current OCR Architecture

```text
Image/PDF
  → born-digital text probe (PDF)
  → nếu chưa đủ text: pdfrx/PDFium raster, mặc định 144 DPI
  → per-operation temporary input
  → serialized flutter_tesseract_ocr 0.4.31 call
  → Tesseract PSM 3
  → Android hOCR ocr_line + ocrx_word boxes
  → review/copy/TXT
  → searchable PDF khi mọi trang có bounding boxes thật
```

Model bundle hiện tại:

| Model | Bytes | SHA-256 |
|---|---:|---|
| `eng.traineddata` | 4,113,088 | `7D4322BD2A7749724879683FC3912CB542F19906C83BCC1A52132556427170B2` |
| `vie.traineddata` | 531,275 | `79DF64CAF7BCFB2A27DF5042ECB6121E196EADA34DA774956995747636D5BFA1` |

Android bridge trả hOCR; iOS bridge hiện chỉ trả plain text. Vì vậy iOS không còn tạo invisible text layer có vị trí giả: app xuất image-only scan PDF kèm TXT. Searchable PDF chỉ được tạo khi geometry thật có sẵn.

## 4. English-first Language Strategy

- `OfflineOcrService.recognizeImages()` mặc định `eng`.
- UI OCR mặc định English và đặt English đầu danh sách.
- `vie` vẫn là lựa chọn riêng; `eng+vie` vẫn có nhưng không chạy mặc định.
- Không triển khai auto-detect vì chưa có benchmark chứng minh tốt hơn lựa chọn rõ ràng.
- Project trước đó không persist OCR-language selection, nên không có stored preference cần migrate. Các lựa chọn hiện có không bị xóa.

English-only làm giảm accuracy nếu người dùng đưa tài liệu Vietnamese nhưng không đổi ngôn ngữ. Đây là trade-off có chủ đích của English-first; UI vẫn cho chọn Vietnamese trước khi retry OCR.

## 5. GitHub Algorithms Reviewed

- [Tesseract](https://github.com/tesseract-ocr/tesseract) và [ImproveQuality](https://github.com/tesseract-ocr/tessdoc/blob/main/ImproveQuality.md): PSM, skew, resolution và cảnh báo preprocessing quá mạnh.
- [tessdata_fast](https://github.com/tesseract-ocr/tessdata_fast): integer LSTM, ưu tiên mobile speed/accuracy compromise.
- [tessdata_best](https://github.com/tesseract-ocr/tessdata_best): accuracy-oriented, model lớn/chậm hơn; chưa bundle vì chưa có device benchmark chứng minh lợi ích.
- [OCRmyPDF](https://github.com/ocrmypdf/OCRmyPDF) và [cookbook](https://github.com/ocrmypdf/OCRmyPDF/blob/main/docs/cookbook.md): rotate/deskew/clean có chọn lọc; skip text để tránh rasterize born-digital PDF; preprocessing có thể xóa chi tiết.
- [OpenCV](https://github.com/opencv/opencv): contour/perspective, adaptive threshold, CLAHE, denoise/deskew là lựa chọn nghiên cứu; không đưa native OpenCV vào production khi fix nhỏ đã giải quyết shadow.
- [PaddleOCR](https://github.com/PaddlePaddle/PaddleOCR): có mobile/multilingual models, nhưng thêm engine thứ hai làm tăng binary, lifecycle và benchmark burden; chưa có bằng chứng tốt hơn Tesseract trong app này.
- [OpenCV Document Scanner](https://github.com/andrewdcampbell/OpenCV-Document-Scanner): tham khảo contour → quadrilateral → perspective transform → enhancement; không copy source vào production.

Các repository trên dùng license permissive/compatible theo license file của chính repository (Tesseract/tessdata/PaddleOCR/OpenCV: Apache-2.0; reference scanner: MIT; OCRmyPDF: MPL-2.0). Không có source ngoài được copy vào DocumentApp.

## 6. Baseline Quality Metrics

Corpus phi cá nhân gồm 15 trang: 13 English và 2 Vietnamese/mixed. Bao phủ printed document, small text, business letter, invoice, receipt, table, two-column, symbols/currency, low-light, skew, shadow, blur, punctuation/mixed case và Vietnamese diacritics. Ground truth được viết độc lập, không lấy từ OCR output.

Normalization CER/WER:

- CRLF → LF.
- Collapse whitespace liên tiếp thành một space.
- Trim đầu/cuối.
- Giữ nguyên punctuation, digit, Unicode và dấu tiếng Việt.
- Không lowercase, bỏ dấu hoặc sửa OCR text để làm đẹp chỉ số.

Baseline Android Profile trước sửa:

| Mode | Pages | Time | CER | WER | Punctuation recall | Digit recall |
|---|---:|---:|---:|---:|---:|---:|
| Production default `eng+vie` | 15 | 8,444 ms | 11.33% | 13.24% | 93.33% | 100% |
| Explicit English PSM 3 | 13 | 6,860 ms | 12.61% | 13.02% | 92.65% | 100% |
| Explicit Vietnamese PSM 3 | 2 | 1,058 ms | 0% | 0% | 100% | 100% |

Baseline nổi bật: shadow page không nhận được ký tự nào; two-column có CER 44.66%, WER 57.14%.

Artifacts: [`baseline-metrics.json`](artifacts/scan_ocr_benchmark/baseline-metrics.json) và [`fixture-ground-truth.json`](artifacts/scan_ocr_benchmark/fixture-ground-truth.json).

## 7. OCR CER/WER Comparisons

Final Android Profile:

| Mode | Pages | Time | CER | WER | Punctuation recall | Digit recall |
|---|---:|---:|---:|---:|---:|---:|
| Production default `eng` trên toàn corpus | 15 | 9,359 ms | 5.94% | 16.18% | 100% | 100% |
| Explicit English PSM 3 | 13 | 8,223 ms | **4.48%** | **5.92%** | 100% | 100% |
| Explicit Vietnamese PSM 3 | 2 | 993 ms | **0%** | **0%** | 100% | 100% |

So sánh English-only trước/sau:

- CER giảm tương đối khoảng **64.5%**.
- WER giảm tương đối khoảng **54.5%**.
- Shadow CER/WER từ 100%/100% xuống 0%/0%.
- Two-column không cải thiện: 44.66%/57.14%; đây là limitation còn lại.

Mixed toàn corpus có WER cao hơn baseline vì final default là English thay vì `eng+vie`; hai trang Vietnamese chạy nhầm English theo đúng phép đo default. Khi chọn `vie`, Vietnamese vẫn 0%/0%.

PSM A/B trên subset six-page:

- PSM 4 và PSM 6 đều CER 8.97%, WER 10.13%.
- Cả hai không sửa reading order của two-column.
- Không đổi global PSM 3 sang single-block mode chỉ để lấy một timing sample nhanh hơn.

## 8. Scan Quality Comparisons

| Fixture | Trước | Sau | Quyết định |
|---|---|---|---|
| Low light | CER/WER 0/0 | 0/0 | Không preprocess thêm |
| Skew ~3° | 0/0 | 0/0 | Giữ Tesseract/native scanner behavior |
| Blur nhẹ | 0/0 | 0/0 | Không sharpen/denoise mù quáng |
| Shadow gradient | 100%/100% | **0/0** | Retry local illumination normalization khi raw OCR rỗng |
| Two-column | 44.66%/57.14% | không đổi | Chưa có fix đáng tin cậy |

Preprocessing shadow dùng integral-image local mean, O(pixels), chỉ chạy khi raw hOCR rỗng. Ảnh enhanced chỉ dùng recognition; scan gốc vẫn dùng cho viewer/PDF. Bản Gaussian thử nghiệm đầu tiên cũng đạt 0/0 nhưng đẩy batch lên 34.4 giây nên đã bị loại bỏ.

Không có số corner-detection/perspective geometry từ camera thật. Source audit xác nhận native full scanner có chức năng này, nhưng không biến source inspection thành runtime claim.

## 9. Searchable PDF Fidelity

Thay đổi:

- Background giữ original scan bytes, không dùng ảnh threshold/enhanced.
- Android parse `ocrx_word` bounding boxes thật; line bbox chỉ là fallback khi hOCR không có word box.
- Mỗi word được đặt riêng, invisible, theo OCR geometry; text extraction không còn clip sau space.
- Output mở lại bằng `pdf_document` và validate page count.
- Born-digital PDF đủ text giữ nguyên bytes: không duplicate layer, không mất vector/link/font.
- PDF có full-page image nhưng chỉ vài text elements không còn bị nhận nhầm là born-digital.
- Text người dùng sửa làm geometry cũ mất hiệu lực; app không tuyên bố searchable layer chính xác và fallback image-only PDF + TXT.
- iOS plain-text-only cũng fallback image-only PDF + TXT.

Final fixture:

| Metric | Baseline | Final |
|---|---:|---:|
| Extracted text CER | 58.33% | **0%** |
| Text elements | 6 | 17 word elements |
| Element center inside OCR box | chưa đo | **100%** |
| Original image present | yes | yes |
| PDF page validation | pass | pass |

`lineBoxAlignment=1.0` là containment test trên một generated fixture, không phải pixel-diff của highlight trên nhiều viewer.

## 10. Performance Before/After

| Measurement | Baseline | Final |
|---|---:|---:|
| English 13-page batch | 6,860 ms | 8,223 ms |
| Production 15-page batch | 8,444 ms | 9,359 ms |
| Vietnamese 2 pages | 1,058 ms | 993 ms |
| 3-page scanned PDF raster + OCR | chưa có | 4,761 ms |

English batch tăng thời gian vì trang shadow nay thực hiện một raw attempt rồi selective retry thay vì trả rỗng nhanh. Final repeat trước safety-only changes dao động 7,551–9,552 ms, vì vậy số đo single-run không đủ để kết luận p95 hoặc một regression chính xác. Không thêm delay giả.

150/200/300 DPI đều CER/WER 0/0 trên fixture 8 pt:

| DPI | Raster | CER/WER |
|---:|---:|---:|
| 150 | 1240×1753 | 0/0 |
| 200 | 1653×2338 | 0/0 |
| 300 | 2480×3507 | 0/0 |

Production giữ khoảng 144 DPI và aspect-preserving clamp 2400 px vì tăng DPI không cải thiện fixture nhưng tăng pixels/RAM. Đây chưa phải kết luận cho mọi scan rất nhỏ.

## 11. Model Size/Memory Impact

- Không thêm model: APK model bytes không tăng.
- `eng`: 3.92 MiB; `vie`: 0.51 MiB.
- Final measured RSS delta production run: khoảng +37.4 MiB. Đây là endpoint RSS chịu ảnh hưởng GC, không phải peak-memory benchmark.
- PDF raster limits: 12 MP/page, 120 MP/batch, 192 MiB encoded pages, 100 pages.
- Direct OCR: 64 MiB/image, 40 MP/image, 192 MiB/batch, 100 pages.
- Scanner: 40 MP/page, 120 MP/batch.
- Selective enhancement downscales OCR-only copy xuống tối đa 2400 px trước integral normalization.

Không có low-memory physical-device profile; vì vậy không tuyên bố các budget này bảo đảm chạy được trên mọi máy giá rẻ.

## 12. Implemented Improvements

1. English là default ở service và UI.
2. Giữ Vietnamese/combined choices.
3. Raw-first selective shadow normalization, O(pixels), isolate.
4. PSM 3 được giữ theo A/B; không đổi máy móc.
5. Aspect-preserving PDF raster và page/pixel/byte budgets.
6. hOCR word boxes thật, malformed hOCR giữ đúng page metadata.
7. Searchable PDF per-word layer, output validation và no-bbox fallback trung thực.
8. Born-digital text extraction với meaningful-text/full-page-image guard.
9. Cancel không trả partial results; UI OCR có progress/cancel và close đặt cancel.
10. Timeout trả control; native call đang chạy giữ file đến khi settle, orphan được scavenger dọn.
11. Native OCR queue và scanner queue tránh shared-state/cache races.
12. Scanner temp ownership, path/symlink guard và lifecycle cleanup.
13. Scan no-op giữ bytes gốc; edited transforms chạy isolate; thumbnail bounded; PDF export stream.

## 13. Vietnamese Regression Results

| Test | Baseline `vie` | Final `vie` |
|---|---:|---:|
| Vietnamese diacritics | CER/WER 0/0 | 0/0 |
| English/Vietnamese mixed | CER/WER 0/0 | 0/0 |

Không có regression trên corpus hiện tại khi người dùng chọn Vietnamese. Nếu để default English, Vietnamese CER/WER tăng như dự kiến; UI cho phép đổi sang `vie` và retry.

## 14. Multilingual Extension Feasibility

Tesseract có traineddata cho Spanish, French, German, Portuguese, Japanese, Chinese, Korean và Arabic, nhưng task này **không tuyên bố app đã hỗ trợ** các ngôn ngữ đó.

Thiết kế tương lai phù hợp:

- English bundle mặc định.
- Vietnamese bundle sẵn như hiện tại.
- Model bổ sung chỉ sau benchmark theo script/language.
- Nếu tải runtime: user consent, HTTPS, checksum, signed/versioned manifest, atomic install, storage display, delete control và offline fallback.
- CJK/Arabic cần test font/script, orientation, word segmentation, binary size, init latency và memory riêng.
- Không dùng auto-detect mặc định trước khi có corpus và confusion/error analysis.

## 15. Android/iOS Compatibility

### Android

- Real Tesseract hOCR Profile run pass trên emulator Android 17/API 37, 1080×2400.
- Word boxes và searchable layer khả dụng.
- Native scanner full behavior phụ thuộc ML Kit scanner availability; plugin có custom fallback.

### iOS

- Scanner source dùng VisionKit.
- Tesseract plugin hiện không trả hOCR trên iOS, chỉ plain text.
- App vẫn OCR/copy/export TXT, nhưng xuất image-only PDF thay vì fake searchable PDF.
- Chưa chạy iOS device/simulator trong task này.

## 16. File Changes

- `lib/engines/scan/src/ocr_service.dart` — English default, limits, raster geometry, cancellation/timeout/temp safety, born-digital extraction, selective preprocessing, hOCR words.
- `lib/engines/scan/src/scanner_service.dart` — scanner queue, app-owned temp, pixel/byte budgets và safe cleanup.
- `lib/engines/scan/src/scan_image_transformer.dart` — isolate transform và bounded resize.
- `lib/engines/scan/src/searchable_pdf_service.dart` — geometry guard, per-word layer và validation.
- `lib/src/screens/scan_review_page.dart` — streaming export, no-op preservation, isolate transforms, bounded previews.
- `lib/src/screens/scan_ocr_page.dart` — English-first UI, born-digital flow, honest no-bbox fallback, cancel behavior.
- `lib/src/screens/tool_input_page.dart` — born-digital routing và OCR progress/cancel.
- `lib/src/screens/tools_page.dart`, `lib/src/navigation/app_shell.dart`, `lib/src/screens/word_media_actions.dart` — scanner ownership cleanup tại các entry point.
- `lib/src/app.dart` — best-effort stale scanner/OCR cleanup.
- `test/engine_scan/*`, `test/readiness_regressions_test.dart` — regression coverage.
- `integration_test/scan_ocr_android_test.dart`, `integration_test/scan_ocr_driver.dart` — corpus, CER/WER, DPI, PDF fidelity và Profile artifacts.
- `docs/reports/artifacts/scan_ocr_benchmark/*` — baseline/intermediate/final evidence.

Các file DOCX/PDF→Image/Images→PDF đang dirty từ task trước được giữ nguyên; Task 03.3 không reset hoặc ghi đè các thay đổi đó.

## 17. Tests Pass/Fail/Skipped

- `dart format`: pass cho file Task 03.3.
- Focused host regression: **24 passed**.
- Android Profile integration `final4`: **pass**.
- Searchable PDF: image + Unicode text + no-geometry rejection: pass.
- Cancel-between-pages, timeout/deferred cleanup, born-digital extraction, scanner path escape: pass.
- `flutter analyze --no-pub`: không có error/warning mới; command còn exit code 1 vì 2 `info` có sẵn tại `cloud_files_page.dart:161–162` (`use_build_context_synchronously`), ngoài scope.
- `git diff --check`: pass trước final report; kiểm tra lại ở handoff.
- Camera thật: **skipped/unavailable** trên emulator.
- iOS runtime: **not run**.
- Full repository test suite: không chạy toàn bộ; dùng focused scanner/OCR/readiness suite và Android Profile.

## 18. Known Limitations

1. Two-column reading order vẫn kém; PSM 4/6 không cải thiện fixture.
2. Không có curved book-page dewarping.
3. Không đo corner/perspective accuracy bằng camera thật.
4. Password-protected born-digital PDF hiện đi raster path để output preview không giữ một PDF mã hóa không kèm password state.
5. Mixed PDF (một số trang digital, một số scan) hiện fallback raster toàn tài liệu; chưa preserve vector từng trang.
6. iOS không có word boxes từ plugin hiện tại nên không có searchable layer chính xác.
7. Native Tesseract call không thể hard-cancel; timeout trả UI nhưng native queue có thể tiếp tục cho tới khi call settle.
8. Memory/RSS chưa được đo trên physical low-end device; không có battery/thermal measurement.
9. Searchable geometry mới được kiểm bằng generated fixture/parser, chưa pixel-diff highlight trên nhiều PDF viewer.
10. Model provenance không được suy đoán chỉ từ kích thước; hash đã ghi để trace binary hiện tại.

## 19. Recommended Future Improvements

1. Benchmark orientation/script detection và layout-aware two-column reconstruction trên corpus lớn hơn.
2. Đo median/p95, cold/warm model initialization và peak RSS trên thiết bị Android thấp/trung/cao.
3. Chạy camera capture thật với printed corner markers để đo corner error và perspective reprojection error.
4. Thêm viewer-level search/highlight pixel-diff cho rotated/mixed-size pages.
5. Nghiên cứu per-page hybrid PDF: preserve born-digital pages, OCR riêng scanned pages, không duplicate text.
6. Đánh giá API hOCR/TSV native cho iOS hoặc bridge có word boxes trước khi bật searchable PDF trên iOS.
7. A/B `tessdata_fast` provenance-confirmed với `tessdata_best` trên thiết bị thật trước mọi thay model.
8. Chỉ nghiên cứu PaddleOCR/OpenCV native nếu corpus mới chứng minh Tesseract/preprocessing nhỏ không đủ.

## Evidence files

- Baseline: [`baseline-metrics.json`](artifacts/scan_ocr_benchmark/baseline-metrics.json)
- Final: [`final4-metrics.json`](artifacts/scan_ocr_benchmark/final4-metrics.json)
- Ground truth: [`fixture-ground-truth.json`](artifacts/scan_ocr_benchmark/fixture-ground-truth.json)
- Intermediate Gaussian regression evidence: [`after-metrics.json`](artifacts/scan_ocr_benchmark/after-metrics.json)

Task 03.3 dừng tại đây; không chuyển sang Task 03.4.
