#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mobile_dir="$repo_root/mobile"
config_file="$mobile_dir/.env"
flutter_sdk_dir="${SMRITI_FLUTTER_SDK_DIR:-/tmp/smriti-flutter-sdk}"

if [[ -x "$flutter_sdk_dir/bin/flutter" ]]; then
  PATH="$flutter_sdk_dir/bin:$PATH"
  export PATH
fi

# Keep CI/Vercel variables authoritative; use mobile/.env as the local fallback.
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
  echo "Example: $0 run -d chrome" >&2
  exit 2
fi

cd "$mobile_dir"
exec flutter "$@" \
  "--dart-define=SUPABASE_URL=$SUPABASE_URL" \
  "--dart-define=SUPABASE_PUBLISHABLE_KEY=$SUPABASE_PUBLISHABLE_KEY"
