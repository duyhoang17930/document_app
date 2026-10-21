# Flatten Report — Template Asset Prep
_Sinh tự động bởi `tools/template_flatten/flatten_templates.py`_

| # | File | Lỗi gốc | Đã sửa gì | Kết quả |
|---|------|---------|-----------|--------|
| 1 | `docx/meeting_note/Document 17.docx` | Font fallback (chấp nhận được) | Không có vMerge — font fallback chấp nhận được — copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 2 | `docx/meeting_note/Document 19.docx` | Font fallback (chấp nhận được) | Không có vMerge — font fallback chấp nhận được — copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 3 | `docx/meeting_note/Document 20.docx` | Font fallback (chấp nhận được) | Không có vMerge — font fallback chấp nhận được — copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 4 | `docx/reports/Document 10.docx` | Font fallback (chấp nhận được) | Không có vMerge — font fallback chấp nhận được — copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 5 | `docx/reports/Document 11.docx` | Font fallback (chấp nhận được) | Không có vMerge — font fallback chấp nhận được — copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 6 | `docx/reports/Document 2.docx` | Font fallback (chấp nhận được) | Không có vMerge — font fallback chấp nhận được — copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 7 | `docx/reports/Document 3.docx` | Font fallback (chấp nhận được) | Không có vMerge — font fallback chấp nhận được — copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 8 | `docx/reports/Document 6.docx` | Font fallback (chấp nhận được) | Không có vMerge — font fallback chấp nhận được — copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 9 | `docx/reports/Document 8.docx` | Font fallback (chấp nhận được) | Không có vMerge — font fallback chấp nhận được — copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 10 | `docx/resumes/Document 21.docx` | Font fallback (chấp nhận được) | Không có vMerge — font fallback chấp nhận được — copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 11 | `docx/resumes/Document 22.docx` | Font fallback (chấp nhận được) | Không có vMerge — font fallback chấp nhận được — copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 12 | `pptx/business_and_productivity/Presentation 11.pptx` | schemeClr (theme color) không được engine đọc | Thay thế 676 thẻ <a:schemeClr> → <a:srgbClr> hex cứng (slides+layouts+masters) | ✅ OK — đã xuất file đã sửa |
| 13 | `pptx/project_report/Presentation 16.pptx` | schemeClr (theme color) không được engine đọc | Thay thế 222 thẻ <a:schemeClr> → <a:srgbClr> hex cứng (slides+layouts+masters) | ✅ OK — đã xuất file đã sửa |
| 14 | `pptx/project_report/Presentation 19.pptx` | schemeClr (theme color) không được engine đọc | Thay thế 154 thẻ <a:schemeClr> → <a:srgbClr> hex cứng (slides+layouts+masters) | ✅ OK — đã xuất file đã sửa |
| 15 | `xlsx/calendars_and_schedules/Workbook 1.xlsx` | Multi-row merge bị vẽ thành dải ngang rời | Không có multi-row merge → copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 16 | `xlsx/budgets/Workbook 12.xlsx` | Multi-row merge bị vẽ thành dải ngang rời | Không có multi-row merge → copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 17 | `xlsx/budgets/Workbook 16.xlsx` | Multi-row merge bị vẽ thành dải ngang rời | Không có multi-row merge → copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 18 | `xlsx/calendars_and_schedules/Workbook 2.xlsx` | Multi-row merge bị vẽ thành dải ngang rời | Tách/xoá 7 multi-row merge trong 1 sheet(s) → single-row hoặc bỏ merge đơn-cột | ✅ OK — đã xuất file đã sửa |
| 19 | `xlsx/calendars_and_schedules/Workbook 3.xlsx` | Multi-row merge bị vẽ thành dải ngang rời | Không có multi-row merge → copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 20 | `xlsx/calendars_and_schedules/Workbook 4.xlsx` | Multi-row merge bị vẽ thành dải ngang rời | Không có multi-row merge → copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 21 | `xlsx/calendars_and_schedules/Workbook 5.xlsx` | Multi-row merge bị vẽ thành dải ngang rời | Không có multi-row merge → copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 22 | `xlsx/planners_and_trackers/Workbook 8.xlsx` | Multi-row merge bị vẽ thành dải ngang rời | Không có multi-row merge → copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 23 | `xlsx/planners_and_trackers/Workbook 9.xlsx` | Multi-row merge bị vẽ thành dải ngang rời | Không có multi-row merge → copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 24 | `xlsx/calendars_and_schedules/Workbook.xlsx` | Multi-row merge bị vẽ thành dải ngang rời | Không có multi-row merge → copy nguyên file | ✅ OK — đã xuất file đã sửa |
| 25 | `xlsx/budgets/Workbook 14.xlsx` | Multi-row merge bị vẽ thành dải ngang rời | Tách/xoá 2 multi-row merge trong 1 sheet(s) → single-row hoặc bỏ merge đơn-cột | ✅ OK — đã xuất file đã sửa |
| 26 | `xlsx/charts/Workbook 22.xlsx` | Multi-row merge bị vẽ thành dải ngang rời | Tách/xoá 6 multi-row merge trong 1 sheet(s) → single-row hoặc bỏ merge đơn-cột | ✅ OK — đã xuất file đã sửa |
| 27 | `xlsx/charts/Workbook 18.xlsx` | Multi-row merge bị vẽ thành dải ngang rời | SKIP — 104 multi-row merges, vượt ngưỡng 50 → không sửa được | ⛔ SKIP — quá phức tạp, nên bỏ khỏi danh sách template |

## ⛔ Danh sách file không sửa được (nên bỏ khỏi template set)

- `xlsx/charts/Workbook 18.xlsx`
