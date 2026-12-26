#!/usr/bin/env bash
set -euo pipefail

mobile_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
config_file="$mobile_dir/.env"
flutter_sdk_dir="${SMRITI_FLUTTER_SDK_DIR:-/tmp/smriti-flutter-sdk}"

if [[ -x "$flutter_sdk_dir/bin/flutter" ]]; then
  PATH="$flutter_sdk_dir/bin:$PATH"
  export PATH
  # The install and build phases may use different users on Vercel.
  git config --global --add safe.directory "$flutter_sdk_dir"
fi

supabase_url_from_env="${SUPABASE_URL-}"
supabase_key_from_env="${SUPABASE_PUBLISHABLE_KEY-}"
if [[ -f "$config_file" ]]; then
  set -a
  # shellcheck source=/dev/null
  source "$config_file"
  set +a
fi
if [[ -n "$supabase_url_from_env" ]]; then
  SUPABASE_URL="$supabase_url_from_env"
fi
if [[ -n "$supabase_key_from_env" ]]; then
  SUPABASE_PUBLISHABLE_KEY="$supabase_key_from_env"
fi

if [[ -z "${SUPABASE_URL-}" || -z "${SUPABASE_PUBLISHABLE_KEY-}" ]]; then
  echo "Supabase build configuration is missing." >&2
  echo "Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in mobile/.env or the build environment." >&2
  exit 2
fi
if [[ $# -eq 0 ]]; then
  echo "Usage: $0 <flutter command and arguments>" >&2
  exit 2
fi

flutter_defines=(
  "--dart-define=SUPABASE_URL=$SUPABASE_URL"
  "--dart-define=SUPABASE_PUBLISHABLE_KEY=$SUPABASE_PUBLISHABLE_KEY"
)
if [[ -n "${SMRITI_API_BASE_URL-}" ]]; then
  flutter_defines+=("--dart-define=SMRITI_API_BASE_URL=$SMRITI_API_BASE_URL")
fi

# Vercel Services share project environment variables across service builds.
# Keep backend-only credentials out of the Flutter toolchain and web output.
unset SUPABASE_SERVICE_ROLE_KEY SUPABASE_SECRET_KEY YOUTUBE_DATA_API_KEY
unset TWILIO_ACCOUNT_SID TWILIO_AUTH_TOKEN TWILIO_FROM_NUMBER

cd "$mobile_dir"
exec flutter "$@" "${flutter_defines[@]}"
