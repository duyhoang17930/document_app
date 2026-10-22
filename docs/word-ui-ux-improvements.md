# Word/DOCX: giao diện Xem/Sửa và in hệ thống

Ngày kiểm tra: 20/10/2026. Phạm vi: Word/DOCX; không thiết kế lại Home,
Excel hoặc PowerPoint. Các màn không phải DOCX vẫn đi qua
`NonWordDocumentEditorPage`.

## Căn cứ thiết kế

Đã đọc [trang App Store được chỉ định](https://apps.apple.com/us/app/office-word-edit-document/id6759957263)
và xem ảnh Word công khai lấy từ Apple Lookup API. Ảnh Word cho thấy thanh tiêu
đề xanh, nội dung trắng và các bảng định dạng/màu trắng. Chưa chạy ứng dụng tham
khảo. Không có ảnh màn in iOS riêng trong lượt đính kèm này để đối chiếu.

Thanh dưới **Xem / Sửa / In / Chia sẻ / Thêm**, các nhóm công cụ và hành vi lưu
là thiết kế theo yêu cầu sản phẩm, không khẳng định giống hệt ứng dụng tham khảo.
Giữ tên DocumentApp, màu xanh của `AppTheme`, không lấy logo hoặc tên thương hiệu
tham khảo. Repository chưa có asset thương hiệu riêng có thể dùng thay launcher
Flutter; đợt này chưa thay launcher bằng một biểu tượng tự đặt.

## Design tokens và bố cục

- `WordUi` dùng `AppTheme.blue` (#2F80ED), nền chọn #E8F1FF, mặt công cụ trắng
  ở giao diện sáng và `colorScheme.surface` ở giao diện tối. Giấy DOCX vẫn trắng.
- Khoảng cách 4/8/12/16/24; icon Material rounded/outline 20–24; nút chính và
  swatch màu có vùng bấm 48; nền nút bo 10; sheet bo theo Material 3.
- Tiêu đề hiện tên thật, rút gọn bằng ellipsis; không còn Text trong suốt dùng
  để làm test tìm thấy tên file. Quay lại là mũi tên, Xong là hành động riêng.
- Footer nằm ở `Scaffold.bottomNavigationBar`, trong SafeArea. Thông báo lỗi
  nằm phía trên footer, không che nút In/Chia sẻ. Nội dung Expanded có không gian
  riêng, không bị footer đè lên trang cuối.
- Công cụ chữ, đoạn, chèn, vẽ và Review thành các nhóm. Các nút trong nhóm wrap
  xuống dòng, panel cuộn khi cần; không dồn toàn bộ chức năng vào một hàng.
- Khi bàn phím mở, ẩn footer xem/chia sẻ để dành chỗ cho tài liệu và công cụ.
  Với chiều cao quá nhỏ, chọn nhóm công cụ đóng bàn phím sau khi giữ selection,
  rồi mở rộng panel; không để panel bị che sau bàn phím.
- Font/cỡ chữ/màu lấy từ selection thật; Undo/Redo dùng `disabled` của API
  headless toolbar 1.47.2. Không bật nút Undo/Redo một cách cố định.
- Animation trạng thái nút và các popup mới 180 ms; `disableAnimations` đặt về
  0. Không animate toàn cây editor, không dùng screenshot thay cho tài liệu.
- Nhãn mới nằm trong ARB Anh/Việt. `intl` 0.20.3 đã có trong lockfile được khai
  báo trực tiếp cho mã ICU sinh tự động; không nâng phiên bản dependency.

## Phiên Xem và Chỉnh sửa

Mở file có sẵn mặc định Xem; chỉ route `?mode=Edit` hoặc nhóm sửa được yêu cầu
chủ động mới vào sửa. Luồng tạo từ Templates truyền mode rõ ràng.

Mobile dùng API `SuperDoc.setDocumentMode('viewing'/'editing'/'suggesting')`
của phiên bản 1.47.2 đang cài. Native fallback dùng `TextField.readOnly`,
`showCursor: false` và bàn phím `none`. Không autofocus khi mở hoặc bấm Sửa.
Xem vẫn cuộn, chọn/copy theo editor, tìm kiếm và chuyển trang; không nhận nhập
liệu hoặc lệnh sửa.

Có ba lớp bảo vệ: UI kiểm tra mode/epoch của callback; Dart command bridge kiểm
tra phiên hiện hành; JS chặn lệnh sửa và transaction `docChanged` khi Xem.
Các editor con được gắn guard khi focus/pointer đổi. Mutation chuyển qua bridge
mang epoch; kết quả picker/menu từ phiên cũ không được sửa phiên mới. Yêu cầu
mode có ACK riêng; mất ACK thì khóa tương tác và yêu cầu JS xác nhận lại Xem.

Chuyển mode không reload DOCX hoặc tạo lại WebView. Giữ instance editor, model,
history và viewport; native fallback giữ `GlobalKey`/State/ScrollController.
Đổi mode hoặc đổi selection không tự tăng revision nếu document không đổi.
Không gọi `markSaved()` khi đổi mode, tìm kiếm, in hoặc chia sẻ.

- **Lưu** giữ nguyên mode sửa; lưu snapshot đã kiểm tra qua pipeline hiện có.
- **Xong** chỉ về Xem nếu không còn dirty và đổi mode thành công. Composition
  native chưa hoàn tất sẽ được giữ nguyên và báo hoàn tất nhập chữ trước khi
  thử lại. WebView dùng blur thông thường và cơ chế chờ composition của exporter;
  không phát sự kiện composition giả hoặc cắt bớt text để thoát.
- Save lỗi giữ nội dung, history và mode sửa. Phân biệt trạng thái lưu file,
  nháp đang chờ/đã lưu, lưu lỗi và file đã lưu.
- Back dùng ba lựa chọn Save/Bỏ thay đổi/Tiếp tục sửa. Bỏ thay đổi thoát phiên,
  giữ file nguồn ở baseline lần commit gần nhất, chờ job đang chạy và xóa draft
  phù hợp để lần mở sau không khôi phục nhầm bản đã bỏ.

## Mapping chức năng

Các mutation vẫn đi qua history/transaction của engine và snapshot OOXML hiện
có; bảng dưới không hàm ý có bộ xuất mới hoặc bỏ validation.

| Nút/nhóm | Command/API | Thay đổi model | Ghi DOCX | Kiểm thử chính |
|---|---|---|---|---|
| Xem / Sửa / Xong | `setEditing`, `setDocumentMode`, native `readOnly` | Mode/selection; Xong có thể lưu trước | Không ghi khi chỉ đổi mode | `view-mode`, `word_workspace`, `word_session_controller` |
| Tìm, trước/sau kết quả | `findText`, selection + reveal | Chỉ selection | Không | `view-mode`, `word_workspace` |
| Font, size, B/I/U/gạch ngang | `setFontFamily`, `setFontSize`, toggle marks | Run marks/typing style | Giữ run và định dạng | `formatting`, `word_selection_toolbar` |
| Màu chữ / highlight | `setFontColor`, `setHighlight` | Mark đúng selection, không tô cả ô | `w:rPr`, phần XML liên quan | `formatting`, `word_selection_toolbar` |
| Căn lề, bullets/numbering, indent | `setTextAlign`, list/indent commands | Paragraph/list properties | XML và numbering qua preservation | `formatting`, kiểm thử Docx formatting |
| Cut/Copy/Paste/Delete | Clipboard + selection commands | Copy không sửa; các lệnh khác có history | Snapshot nội dung hiện hành | `formatting`, read-only guard |
| Undo/Redo | Engine history / drawing history | Hoàn tác/làm lại đúng loại nội dung | Snapshot sau history | `view-mode`, drawing/UI tests |
| Ảnh/camera, thay/resize ảnh | `mediaAction`, picker + epoch | Image node/media, vị trí và kích thước | Media/relationship/DrawingML | `media`, `word_media_ui` |
| Bảng/hàng/cột/gộp/tách | `mediaAction`/`tableAction` | Table nodes, theo khả năng engine | Giữ cấu trúc và guard OOXML | `media`, `word_media_ui` |
| Ngắt trang | `insertPageBreak` | Page break thật trong model | OOXML page break | `page-break`, native page-break tests |
| Vẽ, màu, độ dày, chọn/xóa, Xong nét | Existing drawing model/history | Vector từng nét; Xong chuyển sang chọn | PNG trong DrawingML + vector trong cùng DOCX, không nhân đôi | `drawing-layout`, `word_drawing_objects_persistence`, `word_output_ui` |
| Review/Track/Accept/Reject/Comments | Existing `reviewAction`/native review | Revision/comment hoặc tùy chọn hiển thị | Review OOXML qua snapshot hiện có | `review`, `word_review_flow` |
| Lưu / Save As / Download DOCX | Saver + validated atomic file store | Mark saved chỉ với commit nguồn phù hợp | DOCX đầy đủ từ snapshot | Persistence/autosave/output tests |
| Chia sẻ DOCX / PDF | `WordOutputService` / snapshot→PDF→`Printing.sharePdf` | Không sửa/mark saved | Bản xuất hiện tại | Output/PDF UI tests |
| In | Snapshot→`WordPdfService`→`WordPrintService` | Không sửa/mark saved | Không ghi đè nguồn | Print service/channel/workspace tests |

Không đưa nút giãn dòng hoặc chỉnh khổ giấy/hướng/lề DOCX vào luồng chính: bridge
hiện tại chưa có contract được kiểm thử cho các công cụ đó. Việc chọn giấy trên
màn in không được trình bày như thao tác sửa bố cục Word.

## Kiến trúc in

1. Chốt một snapshot DOCX bất biến qua `saver.exclusive`, gồm chữ, bảng, ảnh,
   PNG hiển thị nét và dữ liệu vector. Snapshot/preservation/validation thất bại
   thì dừng, hiện bước lỗi; tuyệt đối không dùng file nguồn cũ.
2. Thả khóa snapshot trước khi render hoặc chờ màn in. Không bắt buộc Save nguồn
   thành công. Autosave/Save tiếp tục dùng coordinator hiện có.
3. `WordPdfService` tạo PDF bằng renderer hiện có và kiểm tra PDF đầy đủ.
   Mobile render **final content**; desktop ẩn markup trên bản sao riêng.
   Không Accept/Reject hay xóa bình luận trên tài liệu đang sửa.
4. `WordPrintService` kiểm tra PDF, lấy kích thước trang đầu và gọi
   `Printing.layoutPdf` của `printing` 5.14.3: Android Print Framework hoặc
   UIPrintInteractionController trên iOS. Không dựng màn AirPrint giả bằng Flutter.
5. Đây là **PDF phân trang cố định**, `dynamicLayout: false`, margins app bằng 0.
   App không reflow Word sang giấy khác; tùy chọn giấy/fit/duplex phụ thuộc native
   dialog và máy in. Không hứa các tùy chọn có hiệu lực giống nhau trên mọi nền
   tảng. Phạm vi trang và số bản sao do hệ thống áp dụng một lần.
6. Callback native có gọi nhiều lần cũng nhận cùng PDF snapshot, không export
   lại editor. Mỗi lần trả một bản sao bytes để native không đổi cache của lần
   sau. PDF có trang khác kích thước giữ kích thước gốc trong stream.
7. `false` báo đã hủy; `true` chỉ thông báo gửi yêu cầu đến hệ thống, không tuyên
   bố giấy đã in. Error giữ Word/draft. Không giữ mutex Save trong native sheet;
   task render/file tạm được dọn bằng lifecycle hiện có.

## Bằng chứng kiểm thử và giới hạn

- Browser thật trên Chromium với cấu hình touch/mobile: Xem chặn keyboard,
  paste, toolbar, media/review mutation và raw transaction; tìm kiếm không dirty;
  chuyển mode giữ identity/model/viewport; history và stale epoch được kiểm tra.
- Mẫu **tổng hợp** 49 trang có chữ, bảng, ảnh, header/footer: đọc → chuyển trang
  cuối → sửa → xuất → native preservation/validation/atomic save → mở lại Xem.
  Ghép đủ 49 trang bằng bộ ghép PDF native thật; kiểm tra số trang, text từng
  marker và bản sửa mới trong PDF cuối cùng. Không coi đây là
  file cá nhân 49 trang đã gây lỗi trước đó.
- Print service tests kiểm tra callback lặp, PDF cố định, native cancel/error,
  dữ liệu không bị sửa bởi caller. Platform-channel test đi qua plugin `printing`
  thật nhưng đầu native được mock; không chứng minh dialog OS đã mở.
- Widget tests tích hợp cover Xem/Sửa/Save/Xong, thất bại Save và preservation,
  giữ dirty sau hủy in, queue release/retry, tìm kiếm, composition, epoch cũ.
- Golden layout có 320 px/text scale 2, landscape, tablet, Anh/Việt, sáng/tối,
  SafeArea và Reduce Motion. Những ảnh widget dùng native fallback, không phải
  ảnh chụp Android WebView. Không có ảnh app trước sửa được chụp trong lượt này.
- `adb devices -l` không có thiết bị kết nối. Chưa thử Android Save as PDF từ
  native print dialog, chưa profile frame trên điện thoại, chưa thử iOS/macOS
  hoặc máy in vật lý. Không tuyên bố đã kiểm thử các phần này.

Kết quả đã xác nhận trước build:

- `flutter analyze --no-pub`: sạch.
- 21 kiểm thử Flutter liên quan UI/mode/print/bridge/golden, persistence và
  selection: đạt. 17 kiểm thử chạy lại ở các file drawing UI/PDF UI/workspace:
  đạt sau khi sửa race snapshot và cập nhật finder theo nhãn/ngôn ngữ mới.
- Lượt quét toàn bộ Flutter ban đầu: 466 đạt, 20 bỏ qua, 3 thất bại; ba ca này
  đã được sửa và kiểm tra lại ở hai nhóm trên. Không trình bày lượt quét ban
  đầu như một lần full-suite xanh.
- Browser và APK: kết quả cuối được ghi bên dưới khi hoàn tất.

Ảnh widget tích hợp sau sửa:

| Xem | Chỉnh sửa |
|---|---|
| ![Xem DOCX](screenshots/word-ui/view-vi.png) | ![Sửa DOCX](screenshots/word-ui/edit-vi.png) |

Một race ở native snapshot đã được sửa: theo dõi ngay cả future đóng gói DOCX
và future tạo preview bằng `Future.wait`, để lỗi snapshot xảy ra sớm vẫn đi vào
luồng báo lỗi và giải phóng queue, thay vì phát sinh unhandled Future trong lúc
đợi preview. Bộ kiểm thử preservation failure không gọi renderer hoặc native
print và sau đó vẫn Save lại được.

## Các nhóm file thay đổi

- `document_editor_page.dart`, `word_editor_session.dart`, persistence status,
  review/media actions: tích hợp mode và chống callback muộn.
- `word_editor_ui.dart` là barrel; `word_app_bar`, `word_action_bar`,
  `word_tool_groups`, `word_*_toolbar`, `word_more_menu`, `word_ui_tokens`,
  `word_search_sheet`: chrome/tokens và công cụ nhỏ, tái sử dụng.
- Native `docx_engine.dart`, web controller/session/server/surface,
  JS `editor-session.js`/`main.js`/CSS và JS assets build: read-only thật, ACK,
  search, history state và transaction guard.
- `word_print_service.dart`, `word_editor_pdf.dart`, PDF dialog/session:
  native print, chia sẻ PDF, thông báo fixed-page và lỗi snapshot.
- ARB/mã l10n sinh, Templates route, khai báo trực tiếp intl/lockfile và ma trận
  license; các test mới trong `test/word_ui`, browser view-mode/49-page tests,
  test cũ cập nhật để chủ động vào Edit khi thực sự kiểm thử chỉnh sửa.

Ảnh sau sửa được lưu trong `docs/screenshots/word-ui/` khi chạy kiểm thử chụp.
