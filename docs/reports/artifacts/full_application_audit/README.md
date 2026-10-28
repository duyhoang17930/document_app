# Task 04 — audit evidence

Ngày audit: 2026-10-27 (Asia/Bangkok).

Các log trong thư mục này được tạo từ lệnh kiểm tra trên bản sao tạm của repository. Production source, dependency và test trong repository gốc không được sửa. Artifact benchmark cũ được giữ nguyên; kết quả chạy mới được ghi riêng tại đây.

Trạng thái PASS chỉ áp dụng cho assertion thực chạy; static review, kiểm thử bị skip, thiếu môi trường và thiết bị chưa có được ghi riêng trong báo cáo chính.

## Kết quả và cách đọc

- [Báo cáo chính](../../documentapp_full_application_audit_report.md), [issue register](../../documentapp_full_application_issues.md).
- [Final summary](audit_final_summary.json), [coverage matrix](coverage_matrix.md), [inventory](feature_inventory.json).
- Existing suite: 712PASS/24SKIP/0FAIL; Android Profile: 7PASS; exploratory probes: 7FAIL duy nhất.
- `adversarial_windows_events.jsonl`: 4 failed probes (sandbox, rename, settings, signature aspect).
- `print_annotation_events.jsonl`: 1 failed probe; ảnh before/after là fixture raster, không Android Print UI.
- `output_workflow_retry_events.jsonl`: chỉ case partial batch Save/retry được dùng làm finding.
- `output_stale_verified_events.jsonl`: final corrected probe, usesCurrent=false/usesOriginal=true.

Các initial/retry/wiring attempts giữ để trace, không cộng vào test totals hoặc dùng lỗi harness làm product bug. Initial `android_journeys.log` thiếu emulator, không app crash. Native print callback trong benchmark được inject; không phải đo Android system dialog/physical printer.

## Scratch và reproduction

Scratch: `C:\Users\dangh\AppData\Local\Temp\documentapp-audit-a5c04339818c403a957615239dc923da`.

Harness mới chỉ nằm tại scratch: `audit_adversarial_test.dart`, `audit_print_annotation_test.dart`, `audit_output_test.dart`, `audit_android_test.dart`, `audit_android_driver.dart`. Không thêm hoặc sửa test trong project gốc.

Lệnh chạy từ scratch, dùng Flutter binary sẵn có:

```text
flutter test --no-pub --machine --coverage
flutter test --no-pub --machine audit_adversarial_test.dart
flutter test --no-pub --machine audit_print_annotation_test.dart
flutter test --no-pub --machine audit_output_test.dart
flutter drive --no-pub --profile --driver=integration_test/driver.dart --target=integration_test/document_journeys_test.dart -d emulator-5556
flutter drive --no-pub --profile --driver=audit_android_driver.dart --target=audit_android_test.dart -d emulator-5556
```

Analyzer chạy trên repository gốc: `flutter analyze --no-pub`. New probes kỳ vọng behavior đúng và hiện FAIL. Chỉ tính case duy nhất qua các lần retry, không cộng benchmark iterations hoặc hidden setup/teardown.

AVD Pixel_7 do audit khởi chạy headless với `-read-only -no-snapshot-save`, port5556, package thật `com.example.document_app`. Gradle property thử nghiệm không đổi applicationId như dự định. Read-only AVD bảo vệ persisted disk gốc; không tuyên bố acceptance-package isolation.

LCOV chỉ đo host Dart, không native/JavaScript; warmed-process benchmark không gọi là cold-start. Severity totals có phân loại confirmed findings, unverified risks/gates và technical debt. `summarize_evidence.ps1` chỉ tổng hợp báo cáo, không production code. Không commit/push hoặc chuyển sang fix.
