# Prompt cho Claude Code: hoàn thiện Word, giữ giao diện hiện tại

Bạn là kỹ sư phụ trách hoàn thiện chức năng Word/DOCX trong repository DocumentApp. Hãy trực tiếp đọc code, tái hiện lỗi, sửa code, hoàn thiện phần thiếu và kiểm thử. Đây là yêu cầu triển khai, không chỉ phân tích hoặc đưa lời khuyên.

## 1. Mục tiêu và quyền quyết định

Tôi là người B, phụ trách `ooxml_core` và `engine_docx`: mở DOCX, ánh xạ vào editor, chỉnh sửa văn bản/định dạng/ảnh/bảng/vẽ tay/Track Changes và lưu lại DOCX an toàn. Repository đã có code nhưng một số chức năng sai, thiếu hoặc chỉ có giao diện.

**Giữ giao diện hiện tại. Bạn được lựa chọn cách xử lý chức năng dựa trên bằng chứng:**

- Phương án 1: giữ UI, viết lại lớp chức năng của module nếu thiết kế hiện tại không đáp ứng được yêu cầu hoặc sửa chắp vá gây rủi ro lớn hơn.
- Phương án 2: sửa lỗi và phát triển tiếp nếu module đang có nền tảng hợp lý.
- Có thể kết hợp hai phương án theo từng module. Mặc định ưu tiên phương án 2; chỉ viết lại khi giải thích được vấn đề, phạm vi thay thế và cách kiểm chứng tương đương.

Không cần hỏi lại tôi để lựa chọn giữa hai phương án này. Sau khảo sát, ghi quyết định ngắn gọn vào tài liệu rồi tiếp tục triển khai. Không xóa toàn bộ chức năng trước khi có phần thay thế được kiểm chứng. Không dừng ở MVP khi các task đã thống nhất vẫn còn thiếu.

“Hoàn thiện các công cụ Word” ở đây nghĩa là hoàn thiện B01–B22 bên dưới và tất cả thao tác Word hiện xuất hiện trong UI/yêu cầu repository; không tự diễn giải thành tái tạo toàn bộ Microsoft Word. Tính năng ngoài phạm vi phải được ghi riêng.

## 2. Bối cảnh repository cần xác minh

Các đường dẫn sau là điểm bắt đầu, không phải kết luận rằng code đã đúng:

- `pubspec.yaml`: ứng dụng Flutter/Dart.
- `lib/engines/ooxml/`: tên vật lý hiện tại của phần dùng chung OOXML, tương ứng `ooxml_core` trong phân công.
- `lib/engines/docx/`: mô hình Word, XML, định dạng, ảnh/bảng, bảo toàn tài liệu, lưu file và vẽ tay.
- `lib/engines/docx/src/web/`: controller, server loopback, WebView surface.
- `tools/word_editor/package.json`: hiện ghim SuperDoc `1.47.2`; kiểm tra phiên bản thực tế trước khi làm.
- `tools/word_editor/src/`: mã nguồn editor web, bridge, xử lý nhập liệu, viewport, ảnh/bảng và tọa độ vẽ.
- `assets/word_editor/`: bundle được tạo từ nguồn web; không sửa bundle thay cho mã nguồn.
- `lib/src/screens/document_editor_page.dart`, `word_editor_ui.dart`, `word_media_actions.dart`, `word_drawing_overlay.dart` và các file Word liên quan: UI và wiring.
- `lib/core/src/files/`: FileService, atomic save và recovery.
- `test/engine_docx/`, `test/engine_ooxml/`, `test/widgets/`, `tools/word_editor/tests/`: kiểm thử hiện có.
- `docs/offline-word-editor.md`, `word-persistence.md`, `word-images-and-tables.md`, `word-drawing-lifecycle.md`: hợp đồng và giới hạn đã ghi nhận.
- `requirement/`, đặc biệt `requirement/Image/word_*.jpg`: tài liệu/ảnh tham khảo chức năng. Giao diện app hiện có là baseline cần giữ.

Android/iOS hiện dùng SuperDoc trong WebView, desktop có Flutter fallback. Đề xuất trước đây từng nhắc Quill nhưng **không được coi đó là yêu cầu chuyển engine**. Dùng kiến trúc thực tế, không thêm Quill hoặc nâng cấp SuperDoc chỉ vì thuận tiện. Nếu cần đổi dependency, phải chứng minh thiếu khả năng ở phiên bản hiện tại, xem tài liệu chính thức/mã nguồn phiên bản tương ứng và đánh giá tương thích, offline, giấy phép.

Tại thời điểm soạn prompt, working tree có nhiều file sửa/thêm/xóa chưa commit, bao gồm assets. Hãy coi tất cả là công việc đang có của tôi cho đến khi xác minh được. Một số tài liệu tham chiếu `plans/` hoặc `.agents/workflows/development-rules.md` nhưng đường dẫn có thể không tồn tại; kiểm tra thực tế và ghi thiếu, không tự nhận đã đọc.

## 3. Ràng buộc bắt buộc

1. Đọc `AGENTS.md` nếu có và hướng dẫn áp dụng trong repository; đọc `README.md`, `docs/development-rules.md`, `docs/code-standards.md`, các tài liệu Word trước khi sửa.
2. Chạy `git status` và xem diff liên quan để phân biệt baseline với thay đổi của bạn. Không reset/clean/stash, checkout đè, xóa file chưa commit hoặc tự commit/push. Không coi mọi lỗi baseline là do thay đổi mới.
3. Giữ bố cục, màu sắc, icon, vị trí toolbar, chế độ Edit/Insert/Draw/Review và luồng điều hướng hiện tại. Có thể sửa trạng thái enabled/selected, accessibility, bản địa hóa và thêm tương tác tối thiểu cần thiết cho tính năng thiếu. Không thiết kế lại màn hình.
4. Chỉ sửa Word, OOXML và các điểm tích hợp chung thật sự cần thiết. Không tự mở rộng sang PDF/Excel/PPTX, tài khoản, quảng cáo, backend hoặc cloud. Khi sửa shared core, kiểm tra hồi quy các bên dùng chung.
5. Xử lý tài liệu offline trên thiết bị. Không đưa nội dung tài liệu lên dịch vụ ngoài, không thêm CDN/runtime network dependency. Giữ tài nguyên/font cần thiết trong bundle.
6. Không báo thành công bằng toast/snackbar khi chưa thay đổi model/engine hoặc chưa lưu thực sự. Không dùng boolean UI làm dữ liệu Track Changes. Không để nút giả hoặc `TODO` trong luồng được báo hoàn thành.
7. Mọi thao tác chỉnh sửa phải có undo/redo đúng; tích hợp history của engine và `EditCommand` ở nơi phù hợp, tránh hai history ghi cùng một thay đổi. ZIP/XML và xử lý ảnh nặng chạy ngoài UI isolate.
8. Mọi thay đổi DOCX phải bảo toàn part/resource/XML chưa hỗ trợ và các liên kết của chúng. Không tái tạo DOCX tối giản làm mất nội dung gốc. Nếu không bảo toàn được, từ chối thao tác/lưu với lỗi rõ ràng trước khi ghi đè; đó là giới hạn còn tồn tại, không phải hoàn thành task.
9. Không ghi đè file nguồn trước khi bytes xuất và file staging được kiểm tra, atomic commit thành công. Không đánh dấu sạch cho chỉnh sửa mới phát sinh trong lúc lưu snapshot cũ.
10. UI dùng ARB Việt/Anh theo dự án. Không ghi nội dung tài liệu, bình luận, mật khẩu, token hoặc dữ liệu riêng tư vào log.
11. Không sửa test để hợp thức hóa hành vi sai; không dùng text/widget ẩn chỉ để test pass. Test phải kiểm tra hành vi người dùng và dữ liệu thực.
12. Không tự tuyên bố đã kiểm thử thiết bị hoặc Microsoft Word nếu môi trường không có. Phân biệt rõ đã chạy, chưa chạy, bị chặn và kết quả.

## 4. Khảo sát trước khi triển khai

Thực hiện ngay, không chỉ gửi kế hoạch rồi chờ tôi:

1. Đọc kiến trúc, yêu cầu, UI, callback, controller, bridge, engine và cơ chế lưu hiện có.
2. Liệt kê mọi nút/menu/thao tác Word, kể cả menu More, tìm kiếm/thay thế, clipboard, zoom, lưu, xuất và tác giả nếu có. Truy vết đường đi `UI → command → model/engine → export → storage`.
3. Tạo `docs/word-completion-audit.md` với bảng: task/công cụ, file và symbol, hiện trạng, bằng chứng, lỗi tái hiện, phương án sửa/viết lại, ưu tiên, tiêu chí nghiệm thu, test. Trạng thái gồm: chưa có, UI-only, lỗi, có nhưng chưa kiểm chứng, đạt.
4. Chạy baseline test/analysis liên quan; lưu command và kết quả. Không suy ra chức năng đúng chỉ vì có test hoặc tài liệu nói đã hỗ trợ.
5. Tạo `docs/word-completion-plan.md` với thứ tự triển khai và checklist B01–B22. Ghi rõ phần giữ lại và phần thay thế, rồi bắt đầu sửa ngay.

Điểm đáng kiểm tra sớm: trong phiên bản code tại lúc soạn prompt, Review có callback chỉ đổi `_trackChanges`/`_showChanges` hoặc gọi `_showCapability`; Accept/Reject và Add Comment có dấu hiệu chỉ thông báo; tác giả có thông tin cố định. Hãy xác minh lại bằng code thực tế, không mặc định đây là danh sách lỗi đầy đủ.

## 5. Backlog bắt buộc B01–B22

| Mã | Công việc | Kết quả cần nghiệm thu |
|---|---|---|
| B01 | Kiểm kê phạm vi Word theo UI, yêu cầu và code | Ma trận tính năng, hành vi mong đợi, nền tảng và tiêu chí hoàn thành cụ thể; MVP chỉ là mốc trung gian |
| B02 | Hợp đồng với khung app của A | Mở/lưu/đóng/export, dirty state, lỗi/cancel và lifecycle thống nhất với DocumentEngine/FileService hiện có |
| B03 | Hợp đồng OOXML dùng chung với C | Tiện ích ZIP/XML, relationship, content type và tài nguyên độc lập logic Word, không phá bên dùng chung |
| B04 | Bộ DOCX fixture | File tổng hợp không chứa dữ liệu riêng tư: text/style/list/ảnh/bảng/revisions/comments/part chưa hỗ trợ/file lỗi; có kỳ vọng rõ |
| B05 | Đọc/ghi ZIP | Đóng gói hợp lệ, bảo toàn mục không sửa, xử lý lỗi/collision, giới hạn kích thước và đường dẫn bất thường |
| B06 | Tiện ích XML | Namespace theo URI, encoding, escape, Unicode/khoảng trắng; không mất extension khi cập nhật node |
| B07 | Relationship/content type | Target tương đối, internal/external, ID và part name không mặc định cứng; thêm/xóa tài nguyên không tạo dangling reference |
| B08 | Mô hình và nguồn dữ liệu | Quy định rõ nguồn dữ liệu chính trên từng nền tảng; mô hình/adapter không làm lệch selection, dirty, history và XML gốc |
| B09 | Văn bản cơ bản | Gõ/xóa/chèn/paste/tab/xuống dòng/đoạn/Unicode Việt, giữ thứ tự và nội dung qua save–reopen |
| B10 | Định dạng và style | Đậm/nghiêng/gạch chân/gạch ngang, font/cỡ/màu/highlight, căn lề/thụt lề và style/spacing theo UI; đúng vùng chọn và định dạng gõ tiếp |
| B11 | Ánh xạ editor | Model/engine đang dùng ↔ DOCX bảo toàn các thuộc tính hỗ trợ; dùng SuperDoc hiện có, không bắt buộc Delta/Quill |
| B12 | Editor và toolbar | Tất cả callback hoạt động thật; trạng thái toolbar phản ánh selection; undo/redo, clipboard, tìm/thay thế nếu có; không mất vùng chọn khi mở dialog |
| B13 | Ghi sửa trở lại XML | Chỉ sửa vùng liên quan, không mất nội dung ngoài vùng sửa; handles split/merge run/paragraph và nội dung đặc biệt đúng |
| B14 | Lưu an toàn | Save/Save as/export DOCX, staged validation, atomic commit/recovery; đúng snapshot/revision, lỗi/cancel và đóng khi chưa lưu |
| B15 | Danh sách và hyperlink | Bullet/numbering/indent/tiếp tục hoặc khởi động số theo phạm vi UI; liên kết thật, có relationship phù hợp, undo và mở lại đúng |
| B16 | Hình ảnh | Chèn/thay/resize/xóa theo UI, vị trí caret/selection, tỉ lệ và orientation, media/relationship, history; kiểm chứng camera/picker theo nền tảng |
| B17 | Bảng | Chèn, sửa ô, thêm/xóa hàng/cột, merge/split/xóa bảng theo UI; grid/span/content và selection đúng, không làm mất dữ liệu ô |
| B18 | Vẽ tay | Nét/điểm/màu/độ dày/xóa/di chuyển theo UI, tọa độ zoom/scroll/keyboard đúng; vector sửa lại được, preview trong DOCX, không nhân đôi khi lưu nhiều lần |
| B19 | Đọc/hiện Track Changes | Đọc revisions thật, tác giả/thời gian, chọn/điều hướng và chế độ hiển thị theo UI; ẩn/hiện không tự accept/reject |
| B20 | Ghi/xử lý Track Changes | Bật/tắt ảnh hưởng giao dịch thực; thêm/xóa lưu revisions; accept/reject mục chọn đúng, hỗ trợ all nếu UI có; undo/redo và save–reopen đúng |
| B21 | Bảo toàn nội dung ngoài khả năng sửa | Opaque parts, fields/content controls/extensions, header/footer, styles, numbering, media, metadata và relationship không bị mất ngoài ý muốn; bảo toàn cả qua nhiều lần lưu |
| B22 | Tích hợp và bàn giao | Kiểm thử hồi quy, tài liệu API/giới hạn, validation log, bảng hoàn thành có bằng chứng và hạng mục thiết bị chưa chạy |

Hoàn thiện thêm **Comments và tác giả** vì UI Review đã có:

- Bình luận phải gắn với vùng chọn/vị trí có thể xác định, có nội dung và metadata thật, xuất thành cấu trúc DOCX/relationship phù hợp và khôi phục khi mở lại.
- Thao tác trước/tiếp theo phải điều hướng tới đối tượng review đúng theo nhãn; phân biệt bình luận và revision, không tráo ngữ nghĩa.
- Thêm/sửa/xóa/resolve hoặc reply khi UI/yêu cầu có; không tự mở rộng sang cộng tác trực tuyến.
- Tác giả lấy từ metadata tài liệu hoặc danh tính tác giả cục bộ phù hợp; trường chưa có dữ liệu phải biểu diễn trung thực, không dùng tên giả cố định.
- Không trộn comments với Track Changes hoặc đánh dấu revision là bình luận.

## 6. Các hợp đồng hành vi phải kiểm tra

### Chỉnh sửa và selection

- Bôi đen một phần câu rồi định dạng chỉ tác động phần được chọn; caret rỗng áp dụng cho chữ gõ tiếp theo theo ngữ nghĩa editor.
- Mở font/color/dialog/picker không làm selection nhảy hoặc mất. Cancel không làm dirty hoặc thêm history.
- Cut/copy/paste có đúng semantics, không thực thi chuỗi giống HTML. Thử tiếng Việt có dấu, bộ gõ IME, emoji, nhiều dòng, dòng rỗng.
- Undo/redo phục hồi cả văn bản, formatting, tài nguyên và dữ liệu review/drawing liên quan. Công cụ không áp dụng được có trạng thái/văn bản lỗi rõ ràng.

### Mobile/WebView

- Kiểm tra Dart↔JS command acknowledgment, ID request, timeout/error, ready/disposed state và export chunk protocol; không nuốt lỗi command rồi báo thành công.
- Kiểm tra gõ cuối trang, Enter, IME composition, keyboard mở/đóng, zoom, scroll, dialog và app resume. Không giật viewport hoặc cuộn liên tục để căn caret.
- Tọa độ vẽ/ảnh phải thống nhất giữa Flutter/WebView/editor, kể cả scroll và zoom. Không vá tọa độ bằng hằng số thiếu cơ sở.
- Nếu engine không hỗ trợ một thao tác trên fallback, ghi rõ khác biệt và triển khai adapter/giải pháp phù hợp khi cần để hoàn thành; không âm thầm chuyển editor làm mất dữ liệu.

### Save và bảo toàn

- Thử mở → sửa → lưu → đóng → mở lại → sửa tiếp → lưu lần hai. Kiểm tra nội dung thực trong DOCX và editor sau reopen, không chỉ tồn tại file.
- Thử Save as: bản sao có nội dung mới, file nguồn không bị đổi; dirty/session sau Save as tuân theo hợp đồng app đã thống nhất và được test rõ.
- Thử save lỗi, cancel picker, thiếu quyền, storage error, export lỗi/timeout và sửa thêm khi đang save. Không mất nội dung/dirty và có thể thử lại.
- Kiểm tra ZIP/XML/content type/relationship, ảnh và part không sửa; không đòi toàn bộ ZIP giống byte khi nội dung đã đổi.
- Không chặn mọi DOCX phức tạp để né task. Chỉ chặn tình huống có bằng chứng không thể lưu an toàn, giữ file gốc và ghi hạn chế cụ thể.
- Kiểm tra tham chiếu và nội dung các revision/comment được tạo, accept/reject và xóa; không để markup/reference mồ côi. Chế độ xem không được tự thay đổi nội dung lưu.

## 7. Cách triển khai

Làm theo thứ tự rủi ro: mất dữ liệu/lưu → core/bridge/selection → edit/formatting → ảnh/bảng/vẽ → review/comments → hồi quy và hoàn thiện. Nếu audit chứng minh thứ tự khác phù hợp hơn, ghi lý do.

Với từng lỗi hoặc tính năng:

1. Ghi hành vi mong đợi và tái hiện hiện trạng.
2. Tìm nguyên nhân gốc và đường đi dữ liệu, không chỉ sửa biểu hiện trên UI.
3. Thêm regression/acceptance test có ý nghĩa; với sửa tài liệu phải có kiểm tra export/reopen.
4. Sửa hoặc thay module với phạm vi nhỏ, giữ hợp đồng UI và các chức năng đang đúng.
5. Chạy test mục tiêu, cập nhật checklist và bằng chứng. Tiếp tục sang task kế tiếp.

Khi thay module, chạy fixture tương đương trước/sau, loại bỏ nhánh chết sau khi xác minh và cập nhật tài liệu. Không giữ hai triển khai cạnh tranh hoặc thêm fallback âm thầm làm mất định dạng.

Kiểm tra API SuperDoc thực tế trong dependency/source/types/tài liệu chính thức phù hợp phiên bản trước khi gọi command. Không đoán API hoặc dùng optional chaining để che việc command không tồn tại.

## 8. Kiểm thử và lệnh tham khảo

Xác minh toolchain và script thực tế trước khi chạy. Không cài/nâng cấp hàng loạt dependency để xử lý lỗi không liên quan. Nếu cần cài đúng dependency đã khóa, dùng lockfile.

```sh
# Tại root repository
flutter analyze --no-pub
flutter test --no-pub test/engine_ooxml test/engine_docx test/widgets
flutter test --no-pub

# Tại tools/word_editor
npm run build
npm test -- --workers=1
```

Nếu chưa có dependency, khôi phục bằng lệnh phù hợp như `flutter pub get` / `npm ci` trước các lệnh `--no-pub`; không tự cập nhật phiên bản đã khóa. Playwright có thể cần Chromium; ghi rõ nếu môi trường không cho tải/chạy.

Sửa JS/CSS phải rebuild bundle và kiểm tra `assets/word_editor/index.html` trỏ đúng assets, font/license còn đầy đủ. Phân biệt file build do mình tạo với thay đổi baseline. Khởi động lại app để kiểm tra WebView sau rebuild.

Bộ kiểm thử phải bao phủ:

- Unit/domain: ZIP/XML, relationships, commands, export/preservation, review/comment semantics, drawing, atomic save/recovery.
- Widget: thao tác toolbar, selection, enabled state, dialog cancel, dirty, save/exit, lỗi và retry; không chỉ tìm thấy nhãn.
- Browser/integration: gõ/sửa/định dạng/chèn/review → export qua bridge thật → kiểm tra DOCX → reopen và export lần hai.
- File lỗi/không hỗ trợ, path traversal/ZIP bomb và tài nguyên quá giới hạn trong phần xử lý file bị ảnh hưởng.
- Các bên dùng shared core không bị hồi quy. Phone/tablet và Việt/Anh/light/dark theo quy tắc và phạm vi thay đổi của repo.
- Android/iOS thực tế và mở bằng Word/LibreOffice khi môi trường có sẵn. Nếu không có, viết kịch bản kiểm tra thủ công, không ghi là đã pass.

## 9. Điều kiện hoàn thành và bàn giao

Không đánh dấu Done vì đã có code, UI nhìn đúng, unit test pass hoặc đã vô hiệu hóa nút. Mỗi công cụ chỉ Done khi tác động dữ liệu đúng, history/selection đúng, lưu–mở lại đúng khi có persistence và có bằng chứng kiểm thử phù hợp.

Tạo/cập nhật các tài liệu:

- `docs/word-completion-audit.md`: hiện trạng và bằng chứng cuối cùng theo task/nền tảng.
- `docs/word-completion-plan.md`: checklist B01–B22 và công cụ thực tế, đánh dấu phần còn thiếu trung thực.
- `docs/word-completion-validation.md`: lệnh, kết quả, lỗi baseline, test thêm mới, giới hạn môi trường, kịch bản kiểm tra thiết bị.
- Tài liệu Word hiện có nếu hợp đồng/hành vi đã thay đổi.

Báo cáo cuối bằng tiếng Việt: đã sửa gì, module nào giữ/sửa/viết lại và vì sao, test đã chạy và kết quả, việc còn thiếu và nguyên nhân cụ thể. Dẫn đường dẫn file/symbol khi cần. Không tuyên bố “hoàn thiện toàn bộ” nếu còn placeholder, task thiếu hoặc nền tảng chưa được xác minh.

Nếu gặp giới hạn không thể giải quyết trong môi trường hiện tại, hoàn thành các phần độc lập, ghi trạng thái bị chặn và bước tiếp theo chính xác. Không tự thay đổi yêu cầu để coi task là xong. Nếu phải tiếp tục ở phiên làm việc sau, cập nhật checklist và hướng dẫn tiếp tục để không mất tiến độ.

**Bắt đầu ngay: khảo sát repository, lập audit và quyết định theo module, sau đó trực tiếp triển khai và kiểm thử đến khi hoàn thành phạm vi trên.**
