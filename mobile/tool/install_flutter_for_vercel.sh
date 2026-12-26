#!/usr/bin/env bash
set -euo pipefail

# Backend credentials are project-wide in Vercel Services, but this installer
# only needs to download and prepare Flutter.
unset SUPABASE_SERVICE_ROLE_KEY SUPABASE_SECRET_KEY YOUTUBE_DATA_API_KEY
unset TWILIO_ACCOUNT_SID TWILIO_AUTH_TOKEN TWILIO_FROM_NUMBER

flutter_version="${SMRITI_FLUTTER_VERSION:-3.50.4}"
flutter_sdk_dir="${SMRITI_FLUTTER_SDK_DIR:-/tmp/smriti-flutter-sdk}"
archive_path="/tmp/smriti-flutter-${flutter_version}.tar.xz"
archive_url="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${flutter_version}-stable.tar.xz"

if [[ ! -x "$flutter_sdk_dir/bin/flutter" ]]; then
  echo "Installing Flutter $flutter_version for the Vercel web build..."
  curl --fail --location --silent --show-error "$archive_url" --output "$archive_path"
  mkdir -p "$(dirname "$flutter_sdk_dir")"
  rm -rf "$flutter_sdk_dir" /tmp/flutter
  tar -xJf "$archive_path" -C /tmp
  mv /tmp/flutter "$flutter_sdk_dir"
  rm -f "$archive_path"
fi

# Vercel may run the build under a different user than the SDK extraction step.
git config --global --add safe.directory "$flutter_sdk_dir"

"$flutter_sdk_dir/bin/flutter" config --enable-web
"$flutter_sdk_dir/bin/flutter" precache --web
