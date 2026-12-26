#!/usr/bin/env bash
set -euo pipefail

# Backend credentials are project-wide in Vercel Services, but this installer
# only needs to download and prepare Flutter.
unset SUPABASE_SERVICE_ROLE_KEY SUPABASE_SECRET_KEY YOUTUBE_DATA_API_KEY
unset TWILIO_ACCOUNT_SID TWILIO_AUTH_TOKEN TWILIO_FROM_NUMBER

# Keep this aligned with the Flutter release used by the Vercel web build.
flutter_version="3.50.4"
flutter_sdk_dir="${SMRITI_FLUTTER_SDK_DIR:-/tmp/smriti-flutter-sdk}"
version_marker="$flutter_sdk_dir/.simi_flutter_version"
archive_path="/tmp/smriti-flutter-${flutter_version}.tar.xz"
archive_url="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${flutter_version}-stable.tar.xz"

if [[ ! -x "$flutter_sdk_dir/bin/flutter" ]] || \
  [[ ! -f "$version_marker" ]] || \
  [[ "$(cat "$version_marker")" != "$flutter_version" ]]; then
  echo "Installing Flutter $flutter_version for the Vercel web build..."
  curl --fail --location --silent --show-error "$archive_url" --output "$archive_path"
  mkdir -p "$(dirname "$flutter_sdk_dir")"
  rm -rf "$flutter_sdk_dir" /tmp/flutter
  tar -xJf "$archive_path" -C /tmp
  mv /tmp/flutter "$flutter_sdk_dir"
  rm -f "$archive_path"
  printf '%s\n' "$flutter_version" > "$version_marker"
fi

# Vercel may run the build under a different user than the SDK extraction step.
git config --global --add safe.directory "$flutter_sdk_dir"

"$flutter_sdk_dir/bin/flutter" config --enable-web
"$flutter_sdk_dir/bin/flutter" precache --web
