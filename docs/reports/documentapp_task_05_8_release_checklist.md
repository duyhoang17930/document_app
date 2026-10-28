# Task 05.8 — Release checklist

## Quyết định

**Application functional readiness: NOT READY.** RA-02 tái hiện mất một binary nhập riêng do collision với namespace staging. Cần review/fix trong task được duyệt trước khi đổi kết luận.

**Performance/stability readiness: INSUFFICIENT EVIDENCE.** Các assertion output có bằng chứng, nhưng chưa có physical low-RAM/retained-heap/frame-time SLO evidence; cold DOCX/PDF latency đo trên audit AVD còn cao. Native OCR language-switch lifecycle risk RA-05 chưa được đo tác động.

**Overall store readiness: NOT READY.** Có application blocker và các release gates được giao Task 05.7 chưa có evidence phê duyệt. Audit này không tự đóng hoặc thực hiện các gate đó.

## Application và QA gates

| Gate | Trạng thái | Evidence / điều kiện còn thiếu | Owner |
|---|---|---|---|
| Atomic sidecar ownership | **FAIL — P1 RA-02** | Import companion .bak/.tmp rồi save primary làm companion biến mất | Storage |
| Sandbox rejection ở mọi nhánh rename | **FAIL — P2 RA-01 / FA-01** | Same-name no-op bỏ qua validation; sentinel không bị đọc/ghi bởi probe này | Storage |
| Output idempotency giữa targets | **FAIL scoped API — P3 RA-03** | Target B nhận ID/path của A, B không có row; UI mặc định chưa tái hiện | Output workflow |
| Full host suite | **FAIL — P2 RA-04** | 765 pass, 2 fail, 25 skip; hai fail do expected-empty không tính coordination lock | QA/Storage |
| Historical seven probes | **4 PASS / 3 FAIL nguyên bản** | Ba FAIL do count lock/generic image API; semantic rechecks bổ sung 3 PASS, giữ nguyên bản gốc | QA |
| Shell pixel comparison | **KNOWN LIMITATION — FA-13** | 8 shell cases là smoke, không matchesGoldenFile; Word chrome có pixel checks riêng | QA/UI |
| Native OCR handle lifecycle | **UNVERIFIED RISK — RA-05** | Cảnh báo recycle và source thay handle khi đổi language; chưa có retained-leak/OOM proof | OCR/native |
| Thumbnail default policy | **FAIL — P3 RA-06** | Model/provider/missing-store default true, trái yêu cầu default off trước đó; explicit user choice phải được giữ khi sửa | Settings/preview |
| Settings malformed data và locale restoration | **PASS scoped** | Host tests cho wrong-type/missing/null/enum, giữ preference hợp lệ và startup restore | Settings |
| Signature aspect và print appearance | **PASS scoped / còn gaps** | Host và Android PDFium có evidence; không suy ra mọi subtype/CropBox/N-up combination | PDF/Print |
| Saved-output current bytes và batch retry | **PASS scoped / còn gaps** | Host parse/byte assertions và current resolver; multi-part Save As/native receivers chưa full E2E | Output workflow |
| Storage crash consistency | **NOT TESTED** | Không có durable cross-filesystem/DB journal; recoverable exception không chứng minh power-loss atomicity | Storage |
| Native Share receiver và real camera | **NOT TESTED** | Callback/mock và synthetic scan không thay thế receiver/camera vật lý | Platform QA |
| Low-storage, OS kill, upgrade/reboot | **NOT TESTED** | Không inject destructive OS failures trên dữ liệu người dùng | Reliability QA |

Kết quả Android Profile, thumbnail và Android Print UI thực nằm trong báo cáo chính và artifacts/task_05_8; không dùng print callback injected làm bằng chứng system UI. Lượt thumbnail legacy A/B bị auditor dừng do áp lực bộ nhớ được ghi BLOCKED, không đổi thành PASS.

## Release gates do nhóm Task 05.7 phụ trách

| ID | Gate | Evidence hiện tại | Cần owner cung cấp | Status |
|---|---|---|---|---|
| FA-08 | Application identity và release signing | android/app/build.gradle.kts còn release debug signing | Identity/certificate approved; exact signed AAB/IPA, manifest/certificate inspection, install/upgrade proof | **DELEGATED / PENDING EVIDENCE** |
| FA-09 | SF Pro distribution | Font binaries vẫn bundle trong pubspec/assets | Publisher-approved quyền dùng/embedding/distribution cho đúng binary và platform | **DELEGATED / PENDING EVIDENCE** |
| FA-10 | SuperDoc / Syncfusion compliance | Dependencies/bundles hiện hữu; chưa có release sign-off mới trong workspace | Entitlement/license path được phê duyệt, notices và nghĩa vụ distribution cho exact release artifacts | **DELEGATED / PENDING EVIDENCE** |
| FA-15 | Exact dependency/license matrix | Matrix còn pending/phiên bản baseline lịch sử | Versioned resolved dependency/notice matrix và handoff approval | **DELEGATED / PENDING EVIDENCE** |

Thiếu bằng chứng trong repository không chứng minh tổ chức không có license ở bên ngoài. Không có key mới, applicationId mới, signing/license agreement change hay dependency change trong audit.

## Platform evidence

| Platform / lĩnh vực | Trạng thái | Giới hạn |
|---|---|---|
| Windows host Dart/unit/widget | Executed | Full suite có hai contract failures; xem host_cases.csv |
| Android synthetic AVD, Profile | Executed | Fresh AVD riêng; main runtime/conversion evidence trong báo cáo chính; không physical-device certification |
| iOS build/runtime | **BLOCKED environment** | Không có macOS/Xcode/iOS simulator/device |
| Physical Android/iPhone/iPad, printer/camera, TalkBack/VoiceOver | **BLOCKED / NOT TESTED** | Không có hardware; không gộp thành product bugs |
| Live Drive/Dropbox | **NOT TESTED** | Không dùng tài khoản riêng tư; mocks không chứng minh live OAuth/transfer |
| Independent Office visual reference | **NOT TESTED current run** | Semantic export coverage không chứng minh Excel/PowerPoint/Word pixel parity |

## Điều kiện để review lại readiness

1. Review các finding trong issue register, ưu tiên P1 data loss và các regression đã xác minh.
2. Full host suite đạt contract đã được duyệt; không đổi expected correctness chỉ để bỏ failure.
3. Kiểm chứng platform/performance gaps bằng môi trường tương ứng và tiêu chí đo rõ ràng.
4. Release team cung cấp evidence cho FA-08/09/10/15.
5. Review lại exact candidate source/artifact fingerprint trước khi kết luận store readiness.

Đây là checklist/handoff. Task 05.8 chỉ audit; chờ người dùng review trước giai đoạn sửa tiếp theo.
