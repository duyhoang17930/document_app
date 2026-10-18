#!/usr/bin/env bash
set -euo pipefail

# Flutter Driver uninstalls its recorded package after testing. Never let it
# infer that ID from an old app-debug.apk belonging to the main application.
device_id="${1:?Usage: run-android-pdf-acceptance.sh DEVICE_ID}"
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "$repo_root"
acceptance_dir="$(mktemp -d /tmp/document-app-pdf-apk.XXXXXX)"
trap 'rm -rf "$acceptance_dir"' EXIT
ORG_GRADLE_PROJECT_wordPdfAcceptance=true flutter build apk --debug --no-pub \
  -t integration_test/word_pdf_android_test.dart
cp build/app/outputs/flutter-apk/app-debug.apk "$acceptance_dir/acceptance.apk"
sdk_root="${ANDROID_SDK_ROOT:-${ANDROID_HOME:?Set ANDROID_SDK_ROOT or ANDROID_HOME}}"
aapt_tool="$(find "$sdk_root/build-tools" -maxdepth 2 -name aapt -type f | sort -V | tail -1)"
package_info="$("$aapt_tool" dump badging "$acceptance_dir/acceptance.apk")"
if [[ "$package_info" != "package: name='com.example.document_app.pdfacceptance' "* ]]; then
  echo 'Refusing to run: APK is not the isolated PDF acceptance package.' >&2
  exit 1
fi
flutter drive --no-pub --driver=integration_test/driver.dart \
  --target=integration_test/word_pdf_android_test.dart \
  --use-application-binary="$acceptance_dir/acceptance.apk" -d "$device_id"
