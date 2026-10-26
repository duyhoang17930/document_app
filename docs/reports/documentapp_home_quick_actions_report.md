# DocumentApp — Home Quick Actions Direct Navigation

## Phạm vi

Sửa Quick Actions ở Home để bỏ bước trung gian qua Templates/Tools, nhưng giữ nguyên quy trình nhập tên, xác nhận, tạo file, lưu repository và mở editor.

Không thay đổi document engine, scanner, conversion engine, Home UI, Global Background, Liquid Glass hoặc navigation animation.

## Nguyên nhân

`AppShell._showCreateSheet` trước đây gọi `context.go('/templates')` cho cả Word, Spreadsheet và Presentation. Hai PDF actions cũng dùng chung callback rồi `context.go('/tools')`, nên không thể mở trực tiếp chức năng tương ứng.

Ngoài ra, callback cũ vừa đóng bottom sheet vừa điều hướng ngay trong cùng lượt xử lý. Với dialog/route tiếp theo, animation đóng sheet có thể còn đang chạy và làm navigation bị race.

## Cách sửa

- Bottom sheet chỉ trả về một `_CreateSheetAction`.
- Sau khi sheet đóng hoàn toàn, `AppShell` mới thực hiện action tương ứng.
- Đợi reverse transition của sheet và một frame cuối trước khi mở dialog/route tiếp theo; đây là thời gian hoàn tất animation, không phải loading delay giả.
- Tách riêng callback cho Images to PDF, Word to PDF và All tools.
- Mở PDF tool trước, ghi lịch sử recent tool ở background để việc điều hướng không bị chậm bởi metadata tùy chọn.

## Workflow tạo tài liệu

`lib/src/services/new_document_workflow.dart` chứa helper dùng chung cho Home và blank document trong Templates:

```text
Home/Templates
  → TextInputDialog nhập tên
  → Cancel hoặc tên rỗng: dừng, không tạo file
  → tên hợp lệ: tạo bytes DOCX/XLSX/PPTX
  → SandboxFileService.importBytes
  → repository.save
  → /editor
```

Chính sách tên trùng vẫn do `SandboxFileService.importBytes` xử lý bằng tên suffix (`(1)`, `(2)`, ...). Extension được giữ/được thêm đúng loại file. `_creatingBlankDocument` ở Home và `_busy` ở Templates chặn việc tạo trùng do double tap.

## Kết quả Quick Actions

| Action | Kết quả |
|---|---|
| New document | Mở dialog nhập tên → tạo DOCX → `/editor` |
| New spreadsheet | Mở dialog nhập tên → tạo XLSX → `/editor` |
| New presentation | Mở dialog nhập tên → tạo PPTX → `/editor` |
| Scan document | Giữ scanner trực tiếp, không thêm dialog tên |
| Images to PDF | Mở trực tiếp `/tool-input` với `imageToPdf` |
| Word to PDF | Mở trực tiếp `/tool-input` với `wordToPdf` |
| All tools | Mở `/tools` |

Cancel dialog không tạo file. Back từ editor vẫn quay về route trước đó/Home theo stack hiện có; không chèn Templates hoặc Tools vào luồng tạo tài liệu.

## Files đã sửa/thêm

- `lib/src/navigation/app_shell.dart` — action result, direct navigation, shared create handler, double-tap guard.
- `lib/src/navigation/app_shell_actions.dart` — tách ba callback PDF actions.
- `lib/src/services/new_document_workflow.dart` — workflow blank document dùng chung.
- `lib/src/screens/templates_page.dart` — blank Templates tái sử dụng workflow chung; template có asset giữ nguyên luồng riêng.
- `lib/src/screens/tool_input_args.dart` — chuyển args thành type dùng chung.
- `lib/src/screens/app_pages.dart` — export/import type và workflow cho các part hiện có.
- `lib/src/screens/tools_page.dart` — bỏ định nghĩa `ToolInputArgs` trùng.
- `test/navigation/home_quick_actions_test.dart` — test Home tạo ba định dạng và direct PDF/Tools navigation.

## Verification

- `dart format`: pass.
- `flutter analyze --no-pub`: **pass — No issues found**.
- `flutter test --no-pub test/navigation/home_quick_actions_test.dart`: **pass — 2/2**.
- `git diff --check`: pass.

Regression suite Templates/navigation đã chạy nhưng còn các failure có sẵn trong môi trường test hiện tại:

- `template_navigation_test.dart`: 3 case `pumpAndSettle timed out`.
- `navigation_smoke_test.dart`: `pumpAndSettle timed out`.
- `document_flows_test.dart`: test blank template tìm `TextField` dưới `AlertDialog`, trong khi shared UI hiện dùng `AppDialog`; lỗi xuất hiện ở test cũ và không phải lỗi route mới.

Không có Android integration test nào được dùng để tuyên bố runtime trên thiết bị cho task này.
