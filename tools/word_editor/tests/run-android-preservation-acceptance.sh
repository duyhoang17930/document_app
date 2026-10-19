#!/usr/bin/env bash
set -euo pipefail

device_id="${1:?Usage: run-android-preservation-acceptance.sh DEVICE_ID}"
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "$repo_root"
artifacts="$(mktemp -d /tmp/docx-preservation-apk.XXXXXX)"
sdk_root="${ANDROID_SDK_ROOT:-${ANDROID_HOME:?Set ANDROID_SDK_ROOT or ANDROID_HOME}}"
aapt_tool="$(find "$sdk_root/build-tools" -maxdepth 2 -name aapt -type f | sort -V | tail -1)"
restore_main=false
cleanup() {
  rm -rf "$artifacts"
  if [[ "$restore_main" == true ]]; then
    cp build/app/outputs/flutter-apk/document-app-preservation-profile.apk build/app/outputs/flutter-apk/app-profile.apk
  fi
}
trap cleanup EXIT
# Keep the normal profile APK available: the acceptance build uses another ID.
if [[ -f build/app/outputs/flutter-apk/app-profile.apk ]]; then
  original_info="$("$aapt_tool" dump badging build/app/outputs/flutter-apk/app-profile.apk)"
  if [[ "$original_info" == "package: name='com.example.document_app' "* ]]; then
    cp build/app/outputs/flutter-apk/app-profile.apk build/app/outputs/flutter-apk/document-app-preservation-profile.apk
    restore_main=true
  fi
fi
for pages in 49 50 70 100; do
  python3 tools/word_editor/tests/toc-preservation-fixture.py "$artifacts/$pages.docx" "$pages" >/dev/null
done
python3 - "$artifacts" <<'PY'
import sys,json,base64
from pathlib import Path
root=Path(sys.argv[1])
data={f'PRESERVATION_{p}':base64.b64encode((root/f'{p}.docx').read_bytes()).decode() for p in [49,50,70,100]}
(root/'defines.json').write_text(json.dumps(data))
PY
ORG_GRADLE_PROJECT_wordPdfAcceptance=true flutter build apk --profile --no-pub \
  -t integration_test/word_preservation_android_test.dart \
  --dart-define-from-file="$artifacts/defines.json"
cp build/app/outputs/flutter-apk/app-profile.apk "$artifacts/acceptance.apk"
cp "$artifacts/acceptance.apk" build/app/outputs/flutter-apk/docx-preservation-acceptance-profile.apk
package_info="$("$aapt_tool" dump badging "$artifacts/acceptance.apk")"
if [[ "$package_info" != "package: name='com.example.document_app.pdfacceptance' "* ]]; then
  echo 'Refusing to run: APK is not the isolated acceptance package.' >&2
  exit 1
fi
if [[ "${2:-}" == '--build-only' ]]; then
  echo 'Isolated profile acceptance APK ready; no installation or device test attempted.'
  exit 0
fi
flutter drive --profile --no-pub --driver=integration_test/preservation_driver.dart \
  --target=integration_test/word_preservation_android_test.dart \
  --use-application-binary="$artifacts/acceptance.apk" -d "$device_id"
