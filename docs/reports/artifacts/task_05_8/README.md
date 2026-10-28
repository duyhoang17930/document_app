# Task 05.8 — Evidence guide

Audit-only, 2026-10-28, Asia/Bangkok. Source revision và dirty contents được nhận diện bằng revision.txt, git_status_before.txt, git_diff_before.patch và source_manifest_before.json. Source integrity được kiểm tra lại trong source_integrity_verification.json; reports là vùng output được phép.

## Counting

audit_final_summary.json và canonical_current_cases.json là totals cuối. summarize.py parse machine events, loại hidden setup/teardown và xuất cases/coverage/baseline comparison. finalize_summary.py tổng hợp case records; không cộng iterations hoặc runner teardown thành test mới.

Full host suite, raw seven historical cases, new independent behavior/default probes, distinct Android cases và một blocked unsafe benchmark được tính. Supplemental semantic rechecks, unchanged-file retries, baseline-source diagnostic runs, observer attempts, harness compile/asset/timing attempts và manual screenshots không được cộng lần nữa.

FAIL khác nhau được giữ tách: product/API correctness assertions; host lock-contract assertions; historical count/generic-image assumptions. Xem failureClassification trong summary. Không gọi raw historical suite green khi còn ba FAIL.

## Source/scratch isolation

- Production: D:/FAU_App/DocumentApp/document_app.
- Host copy: C:/Users/dangh/AppData/Local/Temp/documentapp-reaudit-05_8-20261028.
- Android/remaining probes: D:/FAU_App/DocumentApp/audit_scratch/task_05_8_app, ngoài production Git repository.
- Retained historical source: C:/Users/dangh/AppData/Local/Temp/documentapp-audit-a5c04339818c403a957615239dc923da.
- Fresh AVD config/userdata: D:/FAU_App/DocumentApp/audit_scratch/task_05_8_avds/Audit058.avd, emulator-5556. Không thao tác dữ liệu emulator-5554 của người dùng.

Initial second-read-only-instance attempt bị emulator lock từ chối; initial C AVD bị thiếu disk space. Fresh AVD trên D thành công. Android app workloads được chạy khi airplane mode bật. Logs setup được giữ, không tính thành product failures.

## Host commands

Chạy từ current host scratch, với SDK đã cài D:/Android/flutter/bin/flutter.bat:

- test --no-pub --machine --concurrency=2 --coverage --coverage-path=<evidence>/coverage.lcov
- test --no-pub --machine audit_adversarial_test.dart audit_print_annotation_test.dart audit_output_test.dart
- test --no-pub --machine audit_new_test.dart audit_semantic_recheck_test.dart
- test --no-pub --machine test/word_pdf/word_pdf_storage_test.dart
- test --no-pub --machine audit_default_preferences_test.dart
- test --no-pub --machine audit_settings_picker_test.dart (final run ở D scratch)

Analyzer chạy trên production, chỉ đọc source: analyze --no-pub. No issues found. Không chạy formatter sửa source. Git diff --check được lưu riêng.

Các probe source được giữ dạng .dart.txt trong probes/, không thêm vào test/ hoặc integration_test/ production. Initial default probe gọi nhầm AppSettings thay vì SettingsSnapshot, chưa chạy scenario; log giữ tại default_preferences_initial_wiring.jsonl. Settings picker initial C scratch asset bundle không còn đủ assets; chuyển probe sang complete D copy. Initial picker heading assertion quan sát title ngoài lazy-list viewport; final harness scroll lại title, giữ expected translation/provider assertions. Các attempt này không phải sản phẩm đã FAIL tương ứng.

Historical print probe có output PNG path hardcoded vào thư mục Task 04. Current PNG được capture sang current_signed_pdf_*.png, rồi historical originals được phục hồi từ pre-run scratch bytes. historical_artifact_preservation.json lưu restored hashes; không dùng current ảnh thay cho historical evidence.

## Android commands

Từ D scratch, các driver mới chỉ ghi evidence Task 05.8:

- drive --no-pub --profile -d emulator-5556 --driver=audit_android_driver.dart --target=audit_android_test.dart --dart-define=OCR_BENCHMARK_LABEL=task05_8
- drive --no-pub --profile -d emulator-5556 --driver=audit_android_driver.dart --target=integration_test/document_thumbnail_memory_android_test.dart --dart-define=THUMBNAIL_RUN=task05_8
- drive --no-pub --profile -d emulator-5556 --driver=audit_android_driver.dart --target=audit_thumbnail_production_test.dart --dart-define=THUMBNAIL_RUN=task05_8_production_only
- drive --no-pub --profile -d emulator-5556 --driver=audit_android_driver.dart --target=integration_test/word_print_e2e_android_test.dart
- drive --no-pub --profile -d emulator-5556 --driver=audit_android_driver.dart --target=audit_native_settings_test.dart

Driver label được chọn bằng process-local AUDIT_OUTPUT_LABEL. Aggregate có 12 actual test bodies; internal teardown không phải test thứ 13. extract_android.py lưu binary PDFs/DOCX/PNGs từ raw reportData vào android_outputs/ và giữ metrics-only summary. Source của wrapper/driver/probes có trong probes/.

### Thumbnail blocked workload

Original full A/B chạy legacy decoder và generate high-resolution fixture trong guest. Khi quan sát severe memory pressure (MemAvailable=0, swap gần đầy, meminfo timeout), auditor force-stop synthetic app. Driver mất service sau stop. Đây là BLOCKED unsafe workload, không assertion PASS và không proof production OOM/leak.

prepare_thumbnail_probe.py giữ mọi correctness assertion, thêm bốn large-image assertions, loại legacy metric workload. JPEG được tạo trên host bằng đúng generator và quality=82, rồi bundle trong scratch assets/images; không đổi production assets/pubspec. SHA-256/length ở thumbnail_fixture_hashes.txt. Production-only probe có source/adaptation diff, metrics và pass log riêng. 48 MP không chạy.

### Real print UI

observe_print_ui.py nhận diện actual com.android.printspooler.ui.PrintActivity, dump XML/capture screenshot rồi Back; không submit physical print. Initial observer dùng dumpsys window windows không có current-focus field ở API này; final observer dùng full dumpsys window. Hai actual UI visits có Page 1 of 3 và rendered document, native integration pass. Không dùng observer detection time làm chính xác preview-ready latency; test lifecycle metrics và screenshot proof là hai loại evidence khác nhau.

### Main-app visual smoke

Build Profile lib/main.dart trong scratch rồi install/launch trên AVD riêng. app_home/files/tools/templates.png, app_add.png, app_naming_cancel.png và XMLs là current screenshots. Naming dialog Cancel quay lại danh sách welcome; không tạo file. app_navigation_smoke.mp4 là clip thao tác ngắn, không frame-time/FPS benchmark.

Các file app_dark_vi_restart/app_language_* thuộc manual picker attempts; không tự coi tên filename là proof Dark/VI đã áp dụng. Initial sequence chưa xác nhận lựa chọn trước restart. Settings host probe và native_settings_profile là evidence programmatic để chốt behavior; log final mới quyết định trạng thái. Không suy ra persistence defect chỉ từ các tap chưa được xác nhận.

## Limitations

iOS/macOS/Xcode và physical hardware thiếu môi trường. Live cloud/OAuth, physical print, camera corner accuracy, screen reader, destructive disk-full/power-loss/process-kill và independent Office visual parity không được chứng minh bởi các case này. RSS là sampled/endpoint process RSS tùy metric, không phải retained-heap hoặc true peak allocator evidence.

Không có production fixes, test/golden changes, SDK/dependency upgrades, release signing/font/license changes, Git reset/clean/checkout/commit/push.
