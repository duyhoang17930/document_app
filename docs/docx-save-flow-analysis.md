# Phân tích luồng lưu DOCX và điều tra lỗi tài liệu trên 20 trang

Ngày điều tra: 19/10/2026. Mốc source: commit `f99d32b` (`feat(word-editor): add evaluate feature`). Báo cáo đọc implementation hiện tại, không sửa logic sản phẩm, dependency, timeout hoặc validation.

Quy ước nhận định:

- **Đã xác nhận từ code.** Có vị trí implementation làm bằng chứng; không đồng nghĩa đã chạy trên thiết bị thật.
- **Đã xác nhận khi chạy.** Có lệnh và kết quả kiểm thử trong mục 8; phạm vi kết luận chỉ trong điều kiện đó.
- **Giả thuyết cần kiểm chứng.** Cơ chế có thể giải thích triệu chứng nhưng chưa chứng minh xảy ra với tài liệu của người dùng.

## 1. Tóm tắt kết quả

**Đã xác nhận từ code.** Android/iOS dùng SuperDoc trong WebView; desktop dùng `DocxDocument` của Dart. Save trên cả hai lấy nội dung hiện tại thành một snapshot DOCX đầy đủ, bổ sung drawing và metadata phục hồi, kiểm tra xung đột với file nguồn, ghi file tạm có validation rồi rename thay file đích. Gõ không ghi trực tiếp vào file nguồn. Autosave lưu một DOCX draft riêng.

**Đã xác nhận từ code.** Không tìm thấy điều kiện chặn Save ở mốc 20/21 trang trong đường chạy đã lần. Có giới hạn theo ZIP: tối đa 20.000 entry, 50 MiB mỗi part, 250 MiB tổng dữ liệu giải nén; có timeout 60 giây cho chờ kết quả export WebView. Các giới hạn này không phải số trang. PDF mobile có giới hạn riêng 500 trang, không phải điều kiện Save DOCX.

**Đã xác nhận từ code.** PDF trong editor dùng chung coordinator và export khi lấy snapshot; hàng đợi được giải phóng trước khi render PDF. Render mobile tạo WebView/server riêng, desktop dùng file/profile LibreOffice riêng. Không thấy luồng chuyển live editor sang chế độ in rồi quên khôi phục. Tuy nhiên PDF vẫn có thể làm tăng mức dùng RAM và tải CPU đồng thời; chưa đo trên điện thoại.

**Giả thuyết cần kiểm chứng.** Các hướng cần ưu tiên là: exporter không giữ được một cấu trúc OOXML trong tài liệu dài khiến preservation từ chối; serialize/transport vượt deadline; áp lực bộ nhớ do nhiều bản sao và nhiều vòng ZIP/XML; JS còn export sau khi Dart timeout. Chưa đủ bằng chứng chọn một hướng làm nguyên nhân gốc.

**Đã xác nhận khi chạy.** Tổng cộng 97 test Dart (hai lượt: 61 + 36) và 2 test trình duyệt đạt. Các test bao phủ export, lưu/mở lại, lỗi validation, retry, draft, xung đột, atomic write và phối hợp Save/PDF trên fixture; có render PDF desktop bằng LibreOffice thật. Chưa tái hiện lỗi với DOCX trên 20 trang của người dùng. Chi tiết và giới hạn nằm ở mục 8.

## 2. Phạm vi code đã đọc và giới hạn môi trường

### 2.1. Các điểm tham chiếu

**Đã xác nhận từ code.** Bảng dưới dùng đường dẫn tương đối từ repository root. Ký hiệu được dùng trong các bảng sau, ví dụ `P:86` là `lib/src/screens/word_editor_persistence.dart`, dòng 86. Số dòng tương ứng mốc source ở đầu báo cáo.

| Ký hiệu | File và điểm đọc chính |
|---|---|
| E | `lib/src/screens/document_editor_page.dart`:202 dirty; 256 drawing; 358 lifecycle; 370 dispose; 385 mở; 519 Save; 585 thoát; 1579 Save As |
| P | `lib/src/screens/word_editor_persistence.dart`:3 snapshot; 38 changed; 53 coordinator; 86 capture; 148 commit |
| Q | `lib/engines/docx/src/persistence/word_save_coordinator.dart`:37 debounce; 75 Save; 108 exclusive; 131 drain; 198 dispose |
| C | `lib/engines/docx/src/web/offline_word_controller.dart`:25 baseline; 109 receive; 267 chunks; 443 export; 498 markSaved; 506 dispose |
| J | `tools/word_editor/src/main.js`:87 changed; 564 export; 620 import; 667 editor update |
| S | `lib/engines/docx/src/web/offline_word_surface.dart`:49 WebView/bridge; 142 dispose |
| H | `lib/engines/docx/src/web/offline_word_server.dart`:23 start; 59 document; 71 assets; 90 close |
| F | `lib/engines/docx/src/docx_file_store.dart`:25 read; 35 snapshot; 42 write; 46 Save As; 68 export; 94 staged validation |
| A | `lib/core/src/files/atomic_file_writer.dart`:12 write; 56 recovery; 132 queue theo path |
| O | `lib/engines/ooxml/src/ooxml_package.dart`:31 open/limits; 128 part copy; 134 XML; 155 patch; 210 encode |
| V | `lib/engines/docx/src/docx_validation.dart`:17 ZIP/CRC, XML và relationships |
| G | `lib/engines/docx/src/docx_export_preserver.dart`:15 preservation; 102 opaque; 114 restore/guard; 153 missing parts; 176 merge records; 205 references; 224 encode |
| X | `lib/engines/docx/src/docx_export_xml.dart`:52 protected signatures; 125 guard; 150 targets; 225 relationships |
| D | `lib/engines/docx/src/persistence/word_draft_store.dart`:36 location; 47 read; 67 write; 100 discardCovered |
| K | `lib/engines/docx/src/persistence/word_draft_codec.dart`:3 draft encode; 25 decode; 70 remove manifest; 89 stamp snapshot |
| R | `lib/src/screens/word_editor_recovery.dart`:4 recovery; 54 draft status |
| U | `lib/src/screens/word_editor_pdf.dart`:4 command; 17 exclusive snapshot; 19 convert; 43 finally |
| B | `lib/src/services/word_pdf/word_pdf_service.dart`:25 convert; 62 mobile renderer; 133 cleanup |
| L | `lib/src/services/word_pdf/word_pdf_desktop.dart`:9 desktop render; 65 deadline; 79 cleanup |
| N | `tools/word_editor/node_modules/superdoc/dist/chunks/src-BurJVv36.es.js`:84285 docChanged; 85084 loadXmlData; 85809 JSON snapshot; 85892 exportDocx; 86018 ZIP |
| T | `tools/word_editor/node_modules/superdoc/dist/chunks/create-theme-B6hyklBz.es.js`:25061 SuperDoc.export; 25082 exportEditorsToDOCX/fallback |
| Z | `tools/word_editor/node_modules/superdoc/dist/chunks/DocxZipper-O2P6S_Ly.es.js`:589 unzip; 592 updateZip; 626 update original archive |

Đã đọc thêm `docx_export_restore.dart`, `docx_export_policy.dart`, các helper row identity/cell margins/run properties; `docx_document.dart`, `docx_engine.dart`; drawing preview/codec; `offline_word_review.dart`, `offline_word_export_diagnostics.dart`; `word_editor_output.dart`; cấu hình autosave; `file_service.dart`; PDF codec, preparation, publisher, task/dialog session; `offline_document_tool_service.dart`; `tools/word_editor/src/pdf/{main,print-pages}.js`; Android `WordPdfChannel.kt`, `WordPdfJob.kt`, `WordPdfPagePrinter.kt`; iOS `WordPdfChannel.swift`; các test ở mục 8.

### 2.2. Source, dependency và bundle thực sự được nạp

**Đã xác nhận từ code.** Có source JavaScript và dependency cài tại chỗ, không chỉ bundle. `tools/word_editor/package.json:12` và `package-lock.json:11` pin SuperDoc **1.47.2**; package cài trong `node_modules` cùng phiên bản. Vite **5.4.21** build entry `index.html`, `pdf.html` vào `assets/word_editor` (`vite.config.js:4–24`). Plugin `superdoc-break-revisions.js:7–38` kiểm tra đúng phiên bản và patch importer/exporter break revisions khi build; vì vậy bản chạy không hoàn toàn là dependency nguyên bản.

**Đã xác nhận từ code.** Flutter khai báo assets tại `pubspec.yaml:53`; H:71 phục vụ `rootBundle`, không phục vụ trực tiếp `tools/word_editor/src`. `assets/word_editor/index.html:5` nạp `index.js`, dòng 17 preload `fonts.js`. Đã đối chiếu implementation export trong `index.js:7`, exporter trong `fonts.js:824`, fallback trong `fonts.js:2147`, ZIP trong `fonts.js:99` với source nêu trên. Bundle dùng `55e3` thay cho literal `55000`; không được kết luận thiếu timeout chỉ vì tìm nguyên chuỗi không thấy.

**Đã xác nhận khi chạy.** Dấu vân tay bundle đã đọc và được test trình duyệt phục vụ trực tiếp, không rebuild trong nhiệm vụ này:

| Asset | Bytes | SHA-256 |
|---|---:|---|
| `assets/word_editor/index.js` | 36.134 | `33d8422456b02bf0b88c9cf2f4c23f7fe1a145327825c60ce978c5e01f2bea44` |
| `assets/word_editor/fonts.js` | 5.552.649 | `f9c87b1e4a0356535cbc30675b5f02f26f600852a2f594dab6456c2fe34307dd` |
| `assets/word_editor/pdf.js` | 3.575 | `bd39397dc114281ff490ac2d1d53db74be32e229a070d7bd562efae7782467ed` |

**Đã xác nhận từ code.** Lock Dart ghi `archive 4.0.9` (`pubspec.lock:20`), `webview_flutter 4.14.1` và Android implementation 4.14.1 (`:1204`, `:1212`), WKWebView implementation 3.27.0 (`:1228`). Đây là phiên bản repository; chưa biết APK/IPA người dùng đang chạy có đúng assets này hay không.

**Đã xác nhận khi chạy.** Môi trường Linux x86_64, Node 18.19.1, npm 9.2.0; metadata SDK Flutter 3.47.7, Dart 3.13.5. Có LibreOffice tại máy. Lệnh `adb devices -l` không kiểm tra được thiết bị vì sandbox chặn mở listener của ADB (`Operation not permitted`); không suy ra danh sách thiết bị rỗng. Không chạy app Android/iOS, không đo RAM WebView hoặc lấy logcat. Không có file lỗi trên 20 trang, OS/WebView version và log lần lưu của người dùng. Không xác nhận fidelity Microsoft Word/WPS hay crash/power loss trên thiết bị thật.

## 3. Nguyên lý lưu hiện tại, giải thích dễ hiểu

Các mô tả trong mục này là **Đã xác nhận từ code**, trừ nơi ghi giả thuyết.

### 3.1. Nội dung nằm ở đâu trong lúc gõ?

Trên Android/iOS, tài liệu được import vào model ProseMirror/SuperDoc trong JavaScript; DOM là phần hiển thị/nhận input. Dart nhận revision, selection và trạng thái, không nhận toàn bộ văn bản mỗi phím gõ (E:419–438; J:87–93, 620–628; N:85809). Drawing của ứng dụng còn có model Dart riêng và được nhập vào snapshot sau export (E:256; P:103–125).

Trên desktop, `DocxDocument` giữ một `OoxmlPackage` trong RAM. Các thao tác sửa patch XML trong package, Flutter xây widget từ model; `TextEditingController` giữ giá trị đang nhập/composition. Ví dụ `docx_document.dart:85–96` sửa paragraph và `O:155` parse/serialize part. E:465–482 ghi history và thông báo thay đổi. Cả hai nền tảng không ghi file gốc theo từng lần gõ.

### 3.2. Lưu toàn bộ file hay chỉ phần sửa?

Trong RAM có thể chỉ thay part hoặc transaction bị ảnh hưởng; `OoxmlChanges` còn giữ delta cho history. Nhưng file DOCX lưu ra là **một ZIP đầy đủ**, không append một mẩu văn bản hay patch vài byte của file cũ.

- Mobile: lấy JSON model hiện tại, chuyển sang XML/updated parts, mở ZIP nền và tạo Blob DOCX mới (N:85809, 85892; Z:592–645). Dart tiếp tục bảo toàn các phần nguồn rồi encode ZIP đầy đủ (G:15–224).
- Desktop: F:35 sao chép bytes của **mọi part** trước await; worker `_encodeSnapshot` (F:98) nén cả archive. `changedPartNames` không biến bước lưu này thành ghi vi sai trên đĩa.
- Drawing, review tracking preference và stamp/draft metadata có thể gây thêm vòng mở/encode ZIP (P:123–132; C:473–478; K:89–120). Những vòng này khác nhau về mục đích, không phải nhiều lần ghi đè file gốc.

### 3.3. Nội dung hiện tại hay bytes lúc mở?

Save lấy snapshot live model. Bytes lúc mở được dùng làm nền bảo toàn, không phải thay thế cho nội dung vừa gõ. C:25 sao chép `_sourceBytes` và giữ `final` suốt phiên. Sau export, G kết hợp nội dung mới với các part opaque của nền như embedded object/custom XML, khôi phục metadata được nhận diện và từ chối mất XML chưa hỗ trợ. Nền này có thể là tài liệu đã chuẩn bị drawing hoặc draft được phục hồi, không nhất thiết byte-for-byte file trên đĩa lúc đầu (E:404–434).

Trước commit, app **đọc lại file đang ở đường dẫn nguồn** và so SHA-256 với `_wordSourceHash`. Nếu chương trình khác thay nguồn, app báo conflict thay vì đè file đó (P:148–158). Hash được cập nhật sau commit; baseline `_sourceBytes` của preserver không đổi sau mỗi Save. Hai khái niệm này không được nhập làm một.

### 3.4. Chưa sửa có đường tắt khác không?

Trong code hiện tại, **không thấy fast path hợp lệ kiểu `!dirty => trả sourceBytes` cho Save/export**. Q:75 luôn enqueue/capture; C:443 luôn yêu cầu JS; J:590 luôn gọi `editor.export`; N:85892 luôn dựng JSON/XML/ZIP. Getter `docChanged` tồn tại tại N:84285 nhưng không tạo nhánh bỏ qua export trong đường đang gọi. Autosave có bỏ yêu cầu khi revision đã được source/draft bao phủ (Q:58, 65, 150); đó là bỏ một lần autosave thừa, không phải export bytes cũ cho nội dung đã sửa.

T:25099–25119 có **fallback** trả `doc.data` khi không có editor hoặc exportDocx thất bại. Đây không phải tối ưu dành cho tài liệu chưa chỉnh sửa. J:583–596 đăng ký sự kiện `exception` quanh export và throw nếu nhận lỗi, nhằm không chấp nhận fallback như một lần lưu thành công. Cần kiểm tra cụ thể nếu nghi exporter đi vào fallback mà không phát lỗi; chưa chứng minh trường hợp đó. Vì vậy nhận xét “chưa sửa lưu được, sửa mới lỗi” chưa đủ để suy ra một fast path ở phiên bản này; còn phải biết thao tác thực hiện, build và phase lỗi.

### 3.5. Trạng thái đã lưu và gõ trong khi lưu

Save chỉ đánh dấu snapshot đã commit **sau** F/A ghi và rename thành công: P:158–167 cập nhật saved XML/review state, gọi `markSaved(snapshot.textRevision)`, mark drawing và hash; Q:87 cập nhật `sourceRevision`. E:525–541 chỉ hiện “Đã lưu” nếu không còn dirty, còn thay đổi mới thì hiện thông báo đã lưu snapshot. Lỗi cập nhật thư viện sau commit có thông báo riêng (E:567–581); lỗi xóa draft không đảo ngược commit đã xong (P:168–187).

Snapshot được chốt trước các công việc bất đồng bộ: desktop copy part ngay; SuperDoc chuyển `state.doc` thành JSON trước khi await converter; J:580 lấy revision tương ứng. Nếu có thêm thay đổi trong lúc nén/ghi, chỉ revision cũ được mark saved, phần mới vẫn dirty và thuộc lần sau. Không được hứa rằng lần Save đang chạy bao gồm cả những ký tự gõ sau mốc snapshot. UI có chặn một số tương tác khi `_saving`/`_capturingWord`; kiểm tra bảo toàn revision vẫn cần vì IME, bàn phím và callback bất đồng bộ có thể tiếp tục (E:2164, 2215; P:101–140; C:498–502).

| Khái niệm | Ý nghĩa, không được đánh đồng |
|---|---|
| Dirty | So live XML/review preference với baseline desktop, JS revision với saved revision mobile, cộng drawing/restored flags (E:202) |
| JS `revision` / `textRevision` | Bộ đếm thông báo thay đổi của editor; gắn với export, không phải ID thay đổi trong Word (J:87; P:18) |
| Coordinator `revision` / snapshot `revision` | Phiên bản của toàn bộ nội dung có thể lưu, kể cả drawing; source/draft revision cho biết phiên bản nào đã commit (Q:22, 37; P:38) |
| Track Changes revisions | Các phần tử/marks như `w:ins`, `w:del`, thay đổi định dạng, tác giả/ID; được Accept/Reject theo chức năng Review. Không tự Accept khi Save |
| Session/stamp | Dấu phiên + revision trong `word/document-app-save.xml`, dùng chống khôi phục draft cũ sau crash (K:89); không phải revision Word |

## 4. Sơ đồ luồng lưu

**Đã xác nhận từ code.** Sơ đồ thể hiện Save nguồn. Nhánh draft/Save As/PDF dùng snapshot chung nhưng có đích và tiêu chí thành công riêng ở mục 6.

```mermaid
flowchart TD
  Open[Đọc nguồn và recovery tmp/bak] --> ValidateOpen[Worker kiểm tra ZIP/XML, hash, phục hồi draft]
  ValidateOpen --> Platform{Nền tảng}
  Platform -->|Android / iOS| Web[SuperDoc model trong WebView]
  Platform -->|Desktop| Native[DocxDocument và OOXML package trong Dart]
  Web --> Change[Chỉnh sửa model, dirty và revision]
  Native --> Change
  Change --> Request[Save: đặt _saving, enqueue coordinator]
  Request --> Gate[Chờ pipeline trước, ưu tiên manual trước draft]
  Gate --> IME[Chờ composition, chốt drawing và phiên bản]
  IME --> Kind{Editor}
  Kind -->|WebView| Export[JS: JSON/XML, ZIP, Blob DOCX]
  Export --> Bridge[36 KiB/chunk, base64, request ID]
  Bridge --> Decode[Dart join và base64Decode]
  Decode --> Preserve[Worker bảo toàn OOXML nguồn, review preference, validate]
  Kind -->|Dart| Copy[Copy mọi part, worker nén ZIP]
  Preserve --> Snapshot[Drawing + stamp thành snapshot bytes]
  Copy --> Snapshot
  Snapshot --> Conflict[Đọc/validate nguồn lại, kiểm tra hash]
  Conflict --> Stage[Ghi .tmp và flush, validate file tạm]
  Stage --> Backup[Copy nguồn sang .bak, flush]
  Backup --> Rename[Rename .tmp thay nguồn]
  Rename --> Saved[Mark đúng snapshot đã lưu, cập nhật hash/revision]
  Saved --> Cleanup[Dọn draft/backup, cập nhật thư viện]
  Cleanup --> UI{Còn dirty?}
  UI -->|Không| Done[Hiện Đã lưu]
  UI -->|Có| Newer[Hiện đã lưu snapshot, thay đổi mới vẫn chờ]
  IME -. lỗi .-> Fail[Lỗi kèm phase, giữ dirty]
  Export -. lỗi / deadline .-> Fail
  Bridge -. lỗi / deadline .-> Fail
  Decode -. lỗi .-> Fail
  Preserve -. từ chối / lỗi .-> Fail
  Copy -. lỗi .-> Fail
  Snapshot -. lỗi .-> Fail
  Conflict -. conflict / lỗi đọc .-> Fail
  Stage -. lỗi .-> Recover[Dọn tmp, thử recovery backup, rethrow]
  Backup -. lỗi .-> Recover
  Rename -. lỗi .-> Recover
  Recover --> Fail
  Fail --> Release[finally: thả khóa Dart và queue; JS tự thả khi task JS kết thúc]
  Newer --> Release
  Done --> Release
  Release --> Retry[Có thể yêu cầu Save lại hoặc draft retry]
```

**Đã xác nhận từ code.** Recovery/validation khi mở có thể lỗi trước khi có editor (E:510); nhánh đó hiển thị lỗi mở. Cleanup draft/metadata sau commit không có nghĩa file nguồn chưa ghi. JS timeout và khóa JS có vòng đời riêng, không nên vẽ Dart `finally` như thể đã hủy được JS.

## 5. Chi tiết từng giai đoạn và bằng chứng code

### 5.1. Bảng giai đoạn

Toàn bộ implementation trong bảng là **Đã xác nhận từ code**. “Không có timeout” nghĩa là không thấy deadline tường minh tại lớp đang xét, không phải hệ điều hành chắc chắn trả kết quả.

| Giai đoạn | File/hàm | Đầu vào → đầu ra | Chạy ở đâu | Timeout/giới hạn | Xử lý lỗi |
|---|---|---|---|---|---|
| Đọc/recovery | E:404; F:25; A:56 | File + tmp/bak → bytes hợp lệ | Async I/O Dart; worker validate | Không deadline đọc; ZIP limits tại O:31 | Không sửa âm thầm file rỗng/hỏng; có thể phục hồi bản hợp lệ; lỗi mở tại E:510 |
| Hash/draft/drawing import | E:405–418; D:47; R:4 | Bytes nguồn → source hash, bytes nguồn hoặc draft đã chọn, drawing | `compute` và I/O; UI chọn recovery | Không deadline toàn bước | Draft hỏng có trạng thái riêng; conflict giữ draft, chặn ghi đè draft |
| Mobile import | S:49; H:23; J:620; N:85084 | Bytes qua localhost → ZIP/XML/model SuperDoc | WebView JS và server Dart | Không deadline mở tổng tại S/J | Main-frame error hiện trên surface; log console chỉ ghi loại lỗi chung |
| Desktop import/edit | E:441; `docx_document.dart:42,85` | Package validated → model; edit → patched XML | Validate worker; getter/patch XML và UI ở Dart UI isolate | Không deadline edit | Exception theo từng command; model giữ package |
| Dirty / autosave trigger | P:38; Q:37 | XML/revision/ink → coordinator revision | Dart UI isolate | Debounce 2s, maxWait 15s, retry 3s (`word_save_config.dart:2`) | Draft failure không mark source saved |
| Serialize requests | Q:75,108,131 | Save/manual/draft/PDF snapshot → một capture tại một thời điểm | Async queue Dart, static map theo document key | Không deadline chờ queue | Capture/action lỗi đi ra future; drain có finally |
| Chờ IME/chốt snapshot | P:86–109; J:574–580 | Live model → phiên bản, ink/sources/XML, JSON | Dart + WebView | Native chờ IME 60s; JS chờ IME 55s trong ngân sách export 60s | Timeout giữ dirty, không ép blur; không có cancel snapshot tức thì |
| JS DOCX export | J:583–597; N:85892; Z:592 | JSON hiện tại + nền ZIP → Blob/Uint8Array | JavaScript/WebView; không thấy worker riêng cho toàn serializer | Dart chờ kết quả 60s, không có watchdog hủy converter JS | Thu exception event, từ chối fallback lỗi; JS finally thả `exporting` |
| Bridge | J:598–608; C:267–285 | Bytes → base64 chunks → bytes DOCX | JS string/JSON, platform bridge; Dart UI isolate decode | 36 × 1024 bytes thô/chunk; chung deadline export | Chỉ nhận ID hiện hành; không có seq/total/checksum trong protocol |
| Preservation | C:467–479; G:15–224; X:125 | Baseline + export → ZIP giữ opaque và edit hợp lệ | `compute` worker isolate | ZIP limits; không deadline riêng | Thiếu part/đổi protected XML/record conflict/reference sai → throw; không ghi nguồn |
| Validation export | C:480–482; V:17 | ZIP preserved → kết quả kiểm tra | `compute` | CRC, XML mọi part `.xml`, relationships/story references; không deadline riêng | Throw nếu cấu trúc sai; không phải kiểm tra đầy đủ ECMA schema/fidelity |
| Drawing + stamp | E:256; P:122–132; K:89 | Export + ink/sources → bytes snapshot | Preview dùng `dart:ui`; encode/stamp dùng worker | Preview scale tối đa 2, cạnh tối đa 2048 px theo E helper; không deadline toàn bước | Capture finally hạ `_capturingWord`; source chưa đổi |
| Conflict check | P:148–157; F:25 | Đọc lại nguồn + hash kỳ vọng → được phép ghi | I/O + worker validation/hash | Không deadline riêng | Hash lệch → throw; không mark saved |
| Atomic write | F:42,94; A:12 | Snapshot → tmp → validated tmp → bak → nguồn mới | Async I/O; staged validation worker | Không deadline ghi; cần chỗ cho source/tmp/bak | Throw, dọn tmp, recovery; giữ backup nếu recovery cũng lỗi |
| Mark saved | P:158–187; Q:87; E:529–563 | Commit thành công → baseline/revisions/UI | Dart | Không deadline metadata/draft cleanup | Draft cleanup bỏ lỗi có chủ đích; metadata lỗi hiện riêng; `_saving` finally reset khi mounted |

### 5.2. Bridge, phân bổ bộ nhớ và validation

**Đã xác nhận từ code.** Chunks không phải streaming trực tiếp xuống file: JS tạo đủ Blob rồi `arrayBuffer`, Dart giữ `List<String>`, `_chunks.join()` tạo chuỗi lớn và `base64Decode` tạo bytes trên UI isolate (C:267–279). Mỗi chunk đầy đủ có 36.864 bytes, chia hết cho 3, nên nối các base64 chunk không chèn padding giữa các chunk đầy đủ. Không thấy giới hạn tổng số chunk/bytes trong transport ứng dụng.

**Đã xác nhận từ code.** Request ID ngăn nhận chunk/done từ export cũ sau khi đã có request mới, và `_export != null` ngăn callback khi đã kết thúc. Nhưng không có index, expectedCount, expectedBytes hoặc checksum; Dart append theo thứ tự nhận. Không chứng minh có mất/đảo chunk trong WebView thật; chỉ chứng minh protocol chưa tự phát hiện chính xác tình huống này. ZIP/CRC/XML validation bắt được nhiều dạng hỏng downstream, không thay thế log đếm chunk.

**Đã xác nhận từ code.** Các bước preservation, ZIP encode native, tracking preference, stamp, validation/hash/draft codec được gọi qua `compute`; không thể kết luận toàn bộ parse/ZIP đều chạy trên main isolate. Tuy nhiên decode base64 và copy part diễn ra ở Dart UI isolate; native `documentXml`/getter/patch parse XML tại `docx_document.dart:42–44`, O:134–166 cũng chạy tại nơi gọi. Preview drawing dùng `PictureRecorder`, `toImage`, `toByteData` (`word_drawing_preview.dart:7–68`), không nằm trong worker ZIP.

**Giả thuyết cần kiểm chứng.** Đỉnh RAM có thể lớn hơn nhiều kích thước DOCX nén: source bytes phía Dart/server/JS, model và XML đã giải nén, JSON export, Blob, arrayBuffer, chuỗi binary/base64, list + joined string, bytes decoded, source/export packages và XML signature maps, archive nén mới, buffers isolate và drawing preview. Base64 tự nó dài khoảng 4/3 bytes gốc; cách VM lưu string và chuyển isolate không được giả định luôn copy toàn bộ hay luôn zero-copy. Cần đo heap/PSS/GC thực tế. Nhiều trang văn bản dễ nén có thể tạo XML rất lớn dù file nén nhỏ; ảnh lớn có thể làm vài trang tốn RAM hơn nhiều trang văn bản.

**Đã xác nhận từ code.** G bảo vệ cấu trúc chưa hỗ trợ bằng signature và số lần xuất hiện (X:52–145); normalize một số trường hợp tương đương và restore metadata đã nhận diện. Validator kiểm CRC thực tế tại O:60–63 vì thư viện archive không tự bảo đảm điều đó chỉ qua đối số `verify`. Những hàng rào này có thể từ chối tài liệu exporter đã làm mất dữ liệu; không được tự coi mọi lần từ chối là false positive.

### 5.3. Khóa, pending request và cleanup

Toàn bộ vòng đời trong bảng là **Đã xác nhận từ code**; cột nguy cơ là phân tích điều kiện, chưa xác nhận gây lỗi trên 20 trang.

| Trạng thái | Ai đặt | Ai xóa | Lỗi/hủy/đóng | Nguy cơ bị kẹt |
|---|---|---|---|---|
| UI `_saving` | E:523,1589; `word_editor_output.dart:7` | finally E:563,1631; output:28 | Reset khi widget còn mounted; widget đóng thì state không còn dùng | Future Save không settle thì finally chưa tới; không có timeout Save tổng |
| `_capturingWord` | P:108 | P:142–145 finally | Được hạ khi capture settle | Worker/render preview/export bị treo thì capture còn bận |
| Q `_running`, static `_pipelines` gate | Q:133–138 | Q:177–183 finally | Lỗi manual được đóng future; draft lỗi chuyển failed/retry | Một capture/I/O không settle có thể giữ cả pipeline cùng document key |
| `_manual`, `_queuedSource` | Q:75–79,116 | Dequeue/reset lúc action bắt đầu, onError; dispose hủy task còn chờ | Save gọi khi còn queued dùng chung future; Save mới khi task trước đã chạy có thể được xếp tiếp | Không phải mọi lần gọi Save đều bị bỏ; queue thiếu deadline tổng |
| `_draftPending`, timers/waiters | Q:37–72 | Q:146–148,198–208 | Draft lỗi retry sau 3s; dispose cancel timer và waiter | Export rất tốn kém có thể khiến draft chiếm thời gian; maxWait không bảo đảm hoàn tất trong 15s |
| C `_processingExport` | C:449 | C:490–494 finally | Timeout/error/dispose làm pending kết thúc; lock giữ cả preserve/validate | Timeout chỉ đặt trên pending JS response, không giới hạn preserve/validate hoặc một execution future treo sau khi response đã đến |
| C `_export`, `_chunks` | C:451–454; nhận chunk:269 | done/error/parse-error; export finally; dispose completeError | Callback sai ID bị bỏ; dispose vô hiệu hóa execute | Không có expected chunks; malformed message trong lúc export có thể fail pending qua catch chung C:295 |
| JS `exporting` | J:569 | J:611–612 finally | JS exception được catch rồi thả | Dart timeout không cancel JS; nếu task JS chưa kết thúc, retry bị trả “not ready”; process crash không chạy finally |
| Request selection/media/review/page | C:42–54, các phương thức tương ứng | Result handler remove; dispose completeError + clear | Có ID/map riêng và timeout riêng (3/5/10/15s tùy loại) | Không được gán nhầm chúng cho export; future timeout không đồng nghĩa request underlying bị hủy ngay |
| Atomic `_pending` theo path | A:132–137 | A:140–143 finally | Write/recovery lỗi thả queue khi action settle | Chỉ trong isolate/process, không phải OS lock; I/O treo hoặc process khác sửa file chưa được loại trừ |
| `_wordPdfDialog` | U:32 | U:43–45 finally | Session/task dispose và cancellation token | Dialog cancel chờ công việc snapshot thật settle, không force-unlock coordinator |
| `WordPdfTask._running`, job ID | `word_pdf_task.dart:24–29` | finally:69–70; dispose tăng ID, cancel | Chặn kết quả muộn; retry tạo ID mới | Một job chưa settle vẫn được coi đang chạy; cần log pending phase |
| `WordPdfService._busy` (static) | B:31–32 | B:57–58 finally | Cleanup mobile trước khi thả convert | Chặn PDF thứ hai toàn process; không chặn trực tiếp Save DOCX |
| PDF native pending render | B:87–108; Kotlin/Swift job | B:133–137 và cleanup native | Render deadline 3 phút; abort tối đa 2s; hủy không publish late output | JS PDF/bitmap/pages có thể gây tải tài nguyên chung dù không giữ Save queue |

**Đã xác nhận từ code.** Dispose Q hủy task chưa chạy và timer; không abort cưỡng bức một write đang chạy. C dispose completeError cho pending, bỏ execute và ignore message sau đóng; S:142 đóng server bất đồng bộ. Save không có nút cancel riêng. Exit bình thường chờ Save/settle/flush và kiểm lại dirty (E:585–647); kill process không bảo đảm chạy dispose/finally. Atomic recovery hỗ trợ nhiều trạng thái gián đoạn nhưng không phải chứng nhận mọi filesystem/power loss đều an toàn.

**Đã xác nhận từ code.** C:457 đặt timeout lên `pending.future` trước khi gọi JS. `Future.wait` còn chờ `_execute` (C:459–465). Vì vậy 60s không phải hard deadline toàn `exportDocument`: sau khi nhận done còn preserve/validate; nếu result đã xong nhưng platform execution future không kết thúc thì vẫn có thể chờ. Chưa quan sát execution treo trong lần chạy này.

## 6. Quan hệ giữa Save, Save As, autosave và PDF

Toàn bộ quan hệ implementation trong bảng là **Đã xác nhận từ code**.

| Thao tác | Phần dùng chung | Đích / mark saved | Khác biệt và ảnh hưởng |
|---|---|---|---|
| Save nguồn | Q.save → P.capture → export/ZIP/drawing/stamp | `_path` hiện tại; mark đúng snapshot sau atomic commit | Đọc/hash lại nguồn trước ghi; cập nhật metadata thư viện sau commit |
| Save As | Q.exclusive → cùng capture | F.saveAs → FileService.importBytes, tên `.docx`, file mới | Không đổi nguồn đang mở, không clear dirty nguồn; sanitize/unique name và atomic staging ở `file_service.dart:59–105` |
| Autosave/draft | Cùng coordinator/capture/export/validation | App support `word-drafts/<hash(documentId)>.docx` (D:36), không phải source | Full DOCX + manifest; debounce 2s/maxWait 15s, retry 3s; UI “đã lưu nháp” khác “đã lưu file nguồn” (R:54) |
| Share/download DOCX | `word_editor_output.dart:13` lấy snapshot qua Q.exclusive | Bản xuất tạm/đích output, không mark source saved | Thả queue trước share sheet/picker (:14–20); lifecycle draft vẫn có thể chạy |
| PDF từ editor / Print | U:17 lấy snapshot cùng queue, bao gồm edit chưa Save | Bản PDF mới hoặc Printing; không mark DOCX saved | Thả queue trước B.convert; không gọi `_commitWordSource` |
| PDF từ Tool Hub | `tool_input_word_pdf.dart:4`; `offline_document_tool_service.dart:202–221` | Đọc bytes file đã lưu rồi convert | Không lấy live editor snapshot hoặc queue phiên editor; không bao gồm edit chưa Save trong editor khác |

**Đã xác nhận từ code.** Mobile PDF dùng server token mới và `pdf.html` thay vì WebView editor đang mở (B:68–100). `tools/word_editor/src/pdf/main.js:34–40` tạo SuperDoc viewing, comments/toolbar tắt, trackedChanges final và virtualization tắt. Print pages chờ layout tối đa 60s, chờ fonts/images rồi clone DOM (`print-pages.js:8–45`). Không đổi chế độ, history hoặc selection live editor.

**Đã xác nhận từ code.** Android `WordPdfJob.kt:38` tạo WebView mới, `:77` chỉ nhận 1–500 trang; `:127–136` dừng WebView/bridge, hủy printer, xóa temp và kết thúc job. iOS có kiểm tra ≤500 tại `WordPdfChannel.swift:70–74`, cleanup tại `:119–122`. Mobile render/abort có deadline ở B:79–107; callback progress được ràng buộc ID và handler được gỡ trong finally. Các giới hạn PDF này không giải thích trực tiếp một Save DOCX ở trang 21.

**Đã xác nhận từ code.** Desktop PDF ghi `snapshot.docx` trong temp, dùng profile LibreOffice riêng với macro security cao (L:13–27), có timeout tiến trình 2 phút và finally kill/cleanup (L:65–95). `word_pdf_prepare.dart:67–70` chỉ ẩn review markup trên package sao chép cho render, không Accept/Reject live document. PDF input có điều kiện từ chối macro/external resource riêng (`word_pdf_codec.dart:7–22`), không được nhầm với DOCX Save validation.

**Đã xác nhận khi chạy.** Test coordination mô phỏng render đang chờ, thành công, lỗi và hủy đều cho Save/autosave tiếp tục với maximum một capture đồng thời (`test/word_pdf/word_pdf_save_coordination_test.dart:15–64`). Đây là kiểm thử logic queue/token bằng fake renderer, không phải bằng chứng điện thoại đủ RAM hay không còn lỗi native channel.

**Giả thuyết cần kiểm chứng.** PDF dù tách editor vẫn giữ thêm model/pages/DOM và bytes PDF; virtualization tắt, clone trang, native trả danh sách PDF từng trang rồi Dart merge. CPU/RAM có thể tác động export Save hoặc khiến OS kill WebView. Có chia sẻ `SandboxFileService` import queue theo root khi publish PDF/Save As (file_service.dart:64); Save nguồn chủ yếu dùng atomic queue theo path. Chưa có bằng chứng PDF giữ `_processingExport` hoặc `_saving` vĩnh viễn trên thiết bị thật.

## 7. Phân tích lỗi tài liệu trên 20 trang

### 7.1. Số trang không tương đương kích thước hay độ phức tạp

**Đã xác nhận từ code.** Save nhận bytes/package, không nhận `pageCount` làm điều kiện cho phép. `pageCount` của C chủ yếu dùng navigation/layout. ZIP limits là giới hạn tài nguyên khi mở package (O:31–65); tài liệu gốc mở được không bảo đảm bản export sau khi thêm media/XML vẫn dưới limits. Số 20.000 ở comments (`docx_comments.dart:59,114`) là độ dài bình luận; số 20.000 ZIP entry cũng không phải 20 trang.

**Giả thuyết cần kiểm chứng.** “Trên 20 trang” có thể chỉ tương quan với TOC, field, nhiều section/header/footer, bảng qua trang, hình/drawing, notes, extension namespace hoặc Track Changes/comments. Cần đo riêng: bytes nén, bytes giải nén, XML lớn nhất, số part, ký tự/run/paragraph, bảng/cell, image tổng/lớn nhất, section, comment và pending revision. Không dùng số trang từ `docProps/app.xml` như bằng chứng layout thực tế vì có thể là cache.

### 7.2. Các hướng điều tra và tiêu chí bác bỏ

| Ưu tiên | Nhận định / bằng chứng | Mức xác nhận với lỗi người dùng | Dữ liệu cần lấy |
|---|---|---|---|
| 1 | Preserver chủ động throw khi mất protected XML/part hoặc conflict record; G:114–171, X:125–145. Có normalization/restore riêng cho field, table identity, numbering, RTL | **Đã xác nhận từ code** có cơ chế từ chối; **Giả thuyết cần kiểm chứng** tài liệu lỗi chạm cơ chế này hoặc bị false positive | Last phase preservation; error code/loại phần tử an toàn; so source/raw export của fixture tái hiện đã được phép kiểm tra. Phân biệt mất dữ liệu thật với serialization tương đương |
| 2 | Export response phải về trong 60s, bao gồm JS IME 55s, serialize/ZIP và bridge; C:457, J:574–606 | **Đã xác nhận từ code** deadline; **Giả thuyết cần kiểm chứng** thực sự vượt 60s | Mốc composition/serialize/transport/received và thời gian từng bước, main-thread long tasks, kích thước |
| 3 | Nhiều buffers, JSON/XML, ZIP và drawing previews; nhiều vòng decode/encode/validate | **Đã xác nhận từ code** pipeline/copies; **Giả thuyết cần kiểm chứng** OOM/GC gây Save lỗi | JS heap, process PSS/peak RAM, GC, logcat renderer crash/low-memory, thời gian drawing/preserve/stamp |
| 4 | Dart timeout thả lock Dart nhưng không abort JS; JS `exporting` chỉ clear trong JS finally | **Đã xác nhận từ code** vòng đời tách; **Giả thuyết cần kiểm chứng** lần retry bị “not ready” vì export cũ | Request IDs cả hai phía, JS export start/end/reject, Dart released, request retry và callback cũ |
| 5 | Transport không có sequence/count/hash; decode trên UI isolate | **Đã xác nhận từ code** thiếu kiểm tra protocol; **Giả thuyết cần kiểm chứng** mất/đảo/cắt dữ liệu thực | expected/received bytes và chunks, seq, done, CRC failure; kiểm tra tính thứ tự thực của WebView bridge |
| 6 | Queue không có deadline toàn pipeline; I/O, worker, drawing còn có thể chờ ngoài export timeout | **Đã xác nhận từ code** phạm vi deadline; **Giả thuyết cần kiểm chứng** phase không settle | queue wait, task kind, key ẩn danh, lock acquire/release, phase start không có end |
| 7 | Hash source ngăn overwrite khi thay đổi ngoài app; A cần tmp + backup, không ghi trực tiếp `content://` | **Đã xác nhận từ code** điều kiện; **Giả thuyết cần kiểm chứng** permission/provider/disk full/source conflict | error type/OS code, storage free bytes, location scheme, sourceHashMatch, bước read/write/flush/rename |
| 8 | PDF dùng snapshot/queue chung ở capture, renderer riêng; có cleanup | **Đã xác nhận từ code** thiết kế tách; **Giả thuyết cần kiểm chứng** ảnh hưởng tài nguyên hoặc job không settle | So Save trước PDF và sau success/failure/cancel, snapshot wait, PDF job cleanup/RAM |

**Đã xác nhận từ code.** Một số lỗi bị làm mất chi tiết khi báo UI: Save catch E:547–561 chỉ hiện thông báo chung + `failurePhase`, không lưu error/stack; Save As E:1628 chỉ hiện chung; lifecycle `flushDraft().catchError` E:364 bỏ lỗi caller; Q:165 ghi phase/failed và retry nhưng không giữ error/stack công khai. `WordDraftStore.read` D:62 quy mọi lỗi đọc/decode thành corrupt. Console WebView chỉ log câu chung (S:59–64). Đây là khoảng trống chẩn đoán, chưa phải chứng cứ nguyên nhân lưu thất bại.

**Đã xác nhận từ code.** Trace có sẵn gồm request ID, elapsed, phase, live revision, số chunks hiện còn giữ, lock và exception type; giữ tối đa 64 bản ghi, chỉ debugPrint ở debug (`offline_word_export_diagnostics.dart:6–20`). `exportMetrics` có bytes và thời gian JS nhưng chỉ được gửi sau done, không có khi exporter chết trước đó; C:138 cũng không lọc metrics theo request hiện hành. `_chunks` được clear sau done, nên trace preservation không còn cho biết tổng chunk đã nhận. Trace JS phase không cập nhật trực tiếp coordinator failurePhase; lỗi serialize/transport thường chỉ hiện phase `export` ở Save, cần xem exportTrace sâu hơn.

### 7.3. Điểm cuối thành công và điểm đầu thất bại

**Giả thuyết cần kiểm chứng.** Với sự cố người dùng: **chưa biết** phase cuối thành công và phase đầu thất bại. Thông tin “mở được” chỉ xác nhận thao tác mở theo quan sát của người dùng, không chứng minh đã lấy snapshot/export/ghi `.tmp` được. Cần log từng request, không suy ra từ UI đang hiển thị trang 21.

**Đã xác nhận khi chạy.** Với fixture kiểm thử: browser export và preservation/mở lại thành công; test Dart đi qua atomic save, retry và recovery. Đó không phải xác định failure boundary của file thực tế trên 20 trang. Không có bằng chứng hiện tại để gọi một timeout, preserver hay tính năng PDF là nguyên nhân gốc.

### 7.4. File gốc và khả năng thử lại

**Đã xác nhận từ code.** Export/preserve/validate thất bại trước commit không ghi nguồn. Atomic writer validate `.tmp` trước khi copy backup/rename; khi lỗi thử recovery, giữ artifact nếu recovery không an toàn (A:24–40,56–97). Hash conflict không overwrite. Sau exception đã settle, finally thả queue/locks và có thể Save lại; draft tự retry sau 3s. Nếu lỗi cấu trúc là deterministic thì thử lại cùng input vẫn có thể thất bại; nếu JS cũ chưa dừng thì retry ngay còn có thể bị từ chối.

**Đã xác nhận khi chạy.** Test xác nhận invalid bytes/XML/CRC không thay nguồn, write failure thả queue, backup recovery và thử lại thành công trên filesystem test. Không bảo đảm file nguyên vẹn trong mọi trường hợp hết dung lượng, mất quyền, OS kill hoặc power loss; cần kiểm tra đúng thiết bị/filesystem. Check hash và write chưa phải giao dịch OS xuyên process; phần mềm khác vẫn có thể sửa nguồn giữa hai bước. Đó là giới hạn bảo vệ, chưa thấy xảy ra trong sự cố này.

## 8. Kết quả kiểm thử thực tế

**Đã xác nhận khi chạy.** Các lệnh dưới chạy trên mốc code đầu báo cáo, không thay sản phẩm. Không chạy lại toàn bộ project hay build APK/IPA trong nhiệm vụ này.

### 8.1. Save/export/preservation/coordinator/draft: 61 test đạt

```sh
flutter test --no-pub --concurrency=1 --reporter expanded \
  test/engine_docx/offline_word_controller_test.dart \
  test/engine_docx/docx_export_preserver_test.dart \
  test/engine_docx/docx_report_preservation_test.dart \
  test/engine_docx/docx_file_store_test.dart \
  test/engine_docx/word_save_coordinator_test.dart \
  test/engine_docx/word_draft_store_test.dart \
  test/engine_docx/word_autosave_ui_test.dart \
  test/engine_docx/word_save_flow_test.dart \
  test/word_pdf/word_pdf_save_coordination_test.dart
```

Kết quả: exit 0, `00:51 +61: All tests passed!`. Bao gồm giữ newer typing dirty khi commit snapshot cũ, không chồng export, ưu tiên manual, lỗi export/disk và retry, xung đột nguồn/draft, mở lại, lifecycle flush, save/exit và ba kết cục PDF giả lập. Có cảnh báo font Helvetica không hỗ trợ Unicode từ fixture PDF; test không thất bại vì cảnh báo này. Không lấy kết quả đó làm bảo đảm hiển thị tiếng Việt trên mọi thiết bị.

### 8.2. Bundle thật trên Chromium: 2 test đạt

```sh
cd tools/word_editor
npm test -- tests/editor.spec.js tests/preservation.spec.js --workers=1
```

Kết quả: exit 0, `2 passed (21.9s)`. Test server đọc `assets/word_editor` (`tests/server.mjs:4–12`), không dùng Vite dev source. Test một mở/export không chỉnh sửa; test còn lại sửa văn bản Việt và emoji, export, đi qua `OfflineWordController`/preserver Dart thật bằng `native_export_test.dart`, kiểm ảnh/bảng/header/footer/break/opaque/references, reload bytes đã preserve và export lần hai.

Giới hạn: bridge trình duyệt được mock thành collector `window.WordBridge`; không chứng minh platform-channel Android không mất chunk khi tải lớn. Helper Dart bơm chunks để kiểm decode/preserve/validate; trong test preservation mặc định output viết bằng `File.writeAsBytes`, không chạy nguyên UI source-hash/stamp/atomic commit. Atomic/source/UI được kiểm riêng ở test Dart. Fixture nhỏ có một page break, không phải tài liệu lỗi 21–30 trang.

### 8.3. Atomic write, UI persistence và vòng đời PDF

```sh
flutter test --no-pub --concurrency=1 --reporter expanded \
  test/core/atomic_file_writer_test.dart \
  test/engine_docx/word_persistence_ui_test.dart \
  test/word_pdf/word_pdf_task_test.dart \
  test/word_pdf/word_pdf_dialog_test.dart \
  test/word_pdf/word_pdf_desktop_test.dart \
  test/word_pdf/word_pdf_prepare_test.dart \
  test/word_pdf/word_pdf_storage_test.dart
```

Kết quả: exit 0, `00:30 +36: All tests passed!`, không có test skip trong lượt này. Bao gồm backup I/O failure/retry, concurrent atomic writers/recovery, symlink refusal, snapshot không chứa thay đổi đến muộn, Save As và cancel Save As, PDF job/dialog cancel/retry/late callback, staged PDF validation và rollback khi publish lỗi. Có cảnh báo Helvetica tương tự lượt đầu.

Test `word_pdf_desktop_test.dart:10` thực sự chạy LibreOffice để convert hai fixture 3 trang (mixed và plain), kiểm text tiếng Việt, header, bảng, hướng trang và xác nhận input bytes không đổi; sau đó kiểm pre-cancel. Kết quả này không phải test Save nguồn sau một lỗi PDF native Android. Tổng hai lượt Dart là **97 test đạt**; thêm **2 test trình duyệt đạt**, không cộng các helper Dart do browser gọi như một suite độc lập trong tổng 97.

### 8.4. Các giới hạn kiểm chứng

Chưa chạy ma trận 1/10/20/21/30 trang mục 9, chưa có file gây lỗi, chưa lấy timeout/OOM/stack của lần Save thật. Test coordinator dùng thời gian giả/future điều khiển, không đo deadline WebView trên thiết bị. Test PDF desktop chỉ render thực tế các fixture được test gọi convert; fixture `pages:12` trong `word_pdf_desktop_test.dart:40–55` chỉ được tạo/prepare trong test này, không được suy ra đã render PDF 12 trang từ đó. Kết quả đạt không chứng minh “không có lỗi nhỏ nào”.

## 9. Log cần bổ sung và cách tái hiện

### 9.1. Bộ log tối thiểu đề xuất, chưa triển khai instrumentation

Đây là **đề xuất để kiểm chứng giả thuyết**, chưa thay đổi code. Dùng `saveAttemptId` xuyên suốt và session ID ngẫu nhiên; không dùng document name/path/email/text làm ID. Tách `snapshotRevision`, `editorRevision`, `sourceRevision`, `draftRevision` và PDF job ID; đây không phải Track Changes IDs.

| Vị trí dự kiến | Event tối thiểu |
|---|---|
| E:519/1579, output và U:4 | operation=`save/saveAs/draft/pdf/share`; attempt/session ID; trigger, platform/app build/bundle hash; bắt đầu/kết thúc, outcome |
| Q:112/131 | enqueue/start/end/released; loại task, queueWaitMs, queue depth, document key ẩn danh, revision trước/sau |
| P:86 | composition wait start/end; snapshot boundary, ink/object counts, requested/captured/current revision |
| J:564/590 | request accepted/rejected; request ID; revision tại snapshot; composition/JSON/XML/ZIP/arrayBuffer start/end, exception code an toàn |
| J:599 và C:267 | bytes thô, expected chunk count, chunk sequence/length, received unique/count, done/late/stale; để có expected/seq cần bổ sung protocol sau khi được triển khai, không giả là hiện có |
| C:275 | join/decode start/end, decoded bytes, compare length/count; exception type + stack đã lọc |
| C:467 và G/V | preserve/track preference/validate start/end; input/output bytes; part count/uncompressed total/largest XML; check/error code, tên loại phần tử an toàn; không ghi XML signature/attribute values |
| P:122 và K:89 | drawing preview/encode/source mapping/stamp start/end, bytes và duration, không log ink JSON |
| P:148 | source-read/hash start/end; `sourceHashMatch` boolean, không cần log hash toàn tài liệu hoặc đường dẫn |
| A:24–44 | stage-write/flush/validate/backup/rename/cleanup outcome + duration; bytes; OS error code; đã commit hay chưa; không lộ file path trong exception |
| P:158 và Q:87 | committed snapshot revision; live revision; dirtyAfter; draft cleanup/library result riêng |
| Mọi finally liên quan | locks before/after, pending request count, cleanup completed, failure phase; ghi end cả success/error/cancel/dispose |
| B/native PDF | PDF job/session ID, snapshot attempt ID, capture done/queue released, render/cancel/timeout/end, renderer destroyed/server closed, page count và memory metrics |

Không log base64, bytes tài liệu, XML, văn bản, bình luận, tác giả, JS source hoặc toàn bộ native console. Error message/FileSystemException/stack có thể chứa đường dẫn/nội dung; giữ **lỗi gốc và stack đã lọc**, mã phân loại + runtime type + OS code, không chỉ câu “Save failed”. Nếu cần bản lỗi đầy đủ, chỉ thu trong kênh chẩn đoán cục bộ có sự đồng ý phù hợp và không đưa vào log thường.

Ví dụ schema log đề xuất; giá trị chỉ minh họa, **không phải log tái hiện**:

```json
{"sessionId":"s-random","saveAttemptId":"a-07","requestId":8,"operation":"save","snapshotRevision":17,"editorRevision":14,"phase":"transport","event":"end","elapsedMs":412,"expectedBytes":128000,"decodedBytes":128000,"expectedChunks":4,"receivedChunks":4,"outcome":"ok"}
{"sessionId":"s-random","saveAttemptId":"a-07","requestId":8,"phase":"preservation","event":"error","errorType":"StateError","errorCode":"protected_xml_changed","stack":"<redacted frame list>","committed":false}
{"sessionId":"s-random","saveAttemptId":"a-07","phase":"cleanup","event":"end","dartExportLocked":false,"coordinatorBusy":false,"jsTaskSettled":"unknown"}
```

### 9.2. Ma trận tái hiện đề xuất, chưa chạy

Mỗi hàng dưới đều là **kế hoạch kiểm thử**, không phải kết quả. Cần fixture có layout/số trang đã xác minh bằng engine thực, không chỉ đặt metadata pages. Dùng cùng font, page size/margins và độ dài nội dung mỗi trang; cố định ảnh/bảng theo cấu hình để tách ảnh hưởng quy mô và cấu trúc.

| Trục | Giá trị |
|---|---|
| Trang | 1, 10, 20, 21, 30 |
| Nội dung | Text thuần; cùng text + bảng; cùng text + ảnh. Bổ sung mẫu bảng qua trang và ảnh dung lượng lớn riêng |
| Chỉnh sửa | Chưa sửa; sửa đúng một ký tự tiếng Việt; giữ tổng cấu trúc còn lại |
| Quan hệ PDF | Save trước khi dùng PDF; Save sau PDF success; sau PDF failure; sau cancel trong snapshot; sau cancel trong render |
| Lặp/retry | Save hai lần liên tiếp; sửa thêm rồi Save; thử lại sau lỗi; đóng/mở lại sau commit; kiểm thử Save As và draft riêng |
| Review | Track Changes off; on có insertion/deletion/comment sẵn; ghi nhận khác biệt, không tự Accept để làm nhẹ file |
| Nền tảng | Android thiết bị gặp lỗi + WebView version; máy RAM khác; iOS nếu cần; desktop control tách riêng |

Quy trình cho mỗi ô:

1. Xác nhận build và fingerprint bundle; sao lưu file đầu vào, ghi thống kê kích thước/parts/cấu trúc ngoài log nội dung. Tạo phiên mới hoặc reset draft có chủ đích để recovery không làm sai mẫu so sánh.
2. Mở, chờ ready, xác nhận số trang thực; thực hiện đúng biến thể edit/PDF của ô. Ghi phase đầu/cuối, thời gian và RAM đỉnh.
3. Nhấn Save, phân biệt không nhận lệnh, đang xếp hàng, lỗi export, lỗi preservation/validation, lỗi write và lỗi metadata sau commit. Nếu fail, ghi last-success/first-failure và lock cleanup trước retry; không force-unlock.
4. Khi Save thành công, mở lại bằng app và công cụ DOCX độc lập; kiểm ký tự sửa, ảnh/bảng/section/break/comment/revisions và ZIP/relationships. Khi fail, xác minh bytes nguồn không thay và trạng thái draft/tmp/bak; không tự xóa artifact trước kiểm tra.
5. Save lần hai/thử lại; kiểm dirty và revision sau commit, thử gõ trong thời gian đang lưu bằng IME/bàn phím thật. Ghi nhận PDF bị hủy đã ngừng publish và source không bị coi đã saved bởi thao tác PDF.
6. So tài liệu cùng số trang nhưng kích thước/ảnh khác, cùng cấu trúc 20→21 trang và mẫu giảm bớt từng loại part. Nếu chỉ một cấu trúc gây lỗi, thu nhỏ thành fixture tối thiểu với cùng lỗi trước khi sửa.

**Giả thuyết cần kiểm chứng.** Một fixture 30 trang text thuần lưu được sẽ bác bỏ giả thuyết “có hard limit 20 trang” cho build/thiết bị đó, nhưng không bác bỏ lỗi do ảnh, XML đặc thù hoặc tài nguyên của file khác. Cần lưu kết quả theo từng ô và failure phase, không chỉ pass/fail theo số trang.

## 10. Đề xuất sửa theo thứ tự ưu tiên, chưa thực hiện sửa

Các mục dưới là **đề xuất có điều kiện**, không tuyên bố đã sửa hoặc đã tìm thấy nguyên nhân gốc.

1. **Lấy failure boundary trước.** Bổ sung instrumentation mục 9 tại attempt/phase/error/cleanup, dùng trace có sẵn trong lúc chờ. Xác định đúng build và thu một lần Save lỗi trên file/thiết bị thực; giữ error/stack đã lọc. Đây là ưu tiên do khoảng trống chẩn đoán đã xác nhận từ code.
2. **Tạo regression fixture từ lỗi thật.** Nếu preservation/validation từ chối, xác định exporter mất dữ liệu thật hay chỉ đổi cách serialize. Sửa translator/preservation hẹp theo semantics được chứng minh và test hai lần save/mở lại, unknown XML, Review. Giữ validation, không chấp nhận nguồn cũ làm kết quả Save mới.
3. **Nếu đo được serialize/transport là bottleneck:** tách timing JSON/XML/ZIP/base64; cân nhắc bỏ bản sao không cần thiết, decode/ghép ở worker, transport có seq/count/length/checksum hoặc phương thức binary phù hợp WebView thực tế. Giữ snapshot nhất quán và bảo toàn đầy đủ part. Chưa chọn API khi chưa kiểm tra platform/version cụ thể.
4. **Nếu có timeout/JS còn chạy sau lỗi:** thiết kế handshake task lifecycle/cancel hoặc waiting-to-settle rõ ràng, lọc callback muộn và retry không chồng exporter. Tính deadline theo phase và evidence; không đơn thuần tăng timeout. Test timeout trước chunk đầu, giữa chunk, sau done và dispose.
5. **Nếu RAM/drawing/ZIP lặp là nguyên nhân:** đo và giảm peak residency, tránh encode/decode nhiều vòng có thể gộp an toàn, giải phóng buffer sớm; giữ drawing preview đúng và không làm giảm chất lượng tài liệu để né lỗi. Đánh giá PDF render song song bằng số liệu; hạn chế cạnh tranh tài nguyên nếu cần, không khóa Save cả phiên PDF một cách vô điều kiện.
6. **Nếu I/O/provider/conflict là nguyên nhân:** xử lý mã lỗi và recovery đúng boundary; kiểm tra dung lượng cho tmp/bak và khả năng rename trên filesystem thực. Save hiện tại yêu cầu `file:`; nếu sản phẩm cần ghi `content://` thì cần adapter/permission transaction được thiết kế và kiểm thử, không ép URI thành local path.
7. **Chốt bằng ma trận và giới hạn thực tế.** Chạy trên thiết bị gặp lỗi, test file >20 trang với text/bảng/ảnh, trước/sau PDF, lỗi/hủy/retry, autosave và edit trong save. Chỉ công bố nguyên nhân gốc hoặc giới hạn dung lượng khi có failure boundary, fixture tái hiện và bằng chứng sửa giải quyết cùng lỗi.

Nhiệm vụ này chỉ tạo báo cáo; không nâng dependency, không tăng timeout, không bỏ validation, không thay logic Save/PDF và không cài instrumentation.
