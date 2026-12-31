#!/usr/bin/env bash
# Run by CI just before `supabase config push`.
#
# Google and Apple sign-in are off in supabase/config.jsonc, so that a deploy never switches on a
# sign-in method that has not been set up. This switches each one on (in CI's copy of the file
# only) when its settings exist in GitHub:
#   Google: the GOOGLE_WEB_CLIENT_ID variable and the GOOGLE_CLIENT_SECRET secret
#   Apple:  the APPLE_SIGN_IN variable set to "true"
# See docs/auth.md.
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG=${CONFIG:-supabase/config.jsonc}

switch_on() {
  local name="$1"
  if ! grep -q "\"enabled\": false, // ci:$name\$" "$CONFIG"; then
    echo "::error::Can't find the '// ci:$name' line in $CONFIG, so $name sign-in can't be switched on."
    exit 1
  fi
  sed -i.bak "s|\"enabled\": false, // ci:$name\$|\"enabled\": true, // ci:$name|" "$CONFIG"
  rm -f "$CONFIG.bak"
}

if [ -n "${GOOGLE_WEB_CLIENT_ID:-}" ]; then
  if [ -z "${SUPABASE_AUTH_EXTERNAL_GOOGLE_CLIENT_SECRET:-}" ]; then
    echo "::error::GOOGLE_WEB_CLIENT_ID is set but the GOOGLE_CLIENT_SECRET secret is missing. Add it, or remove the variable."
    exit 1
  fi
  switch_on google
  echo "Google sign-in: on"
else
  echo "Google sign-in: off (no GOOGLE_WEB_CLIENT_ID variable yet)"
fi

if [ "${APPLE_SIGN_IN:-}" = "true" ]; then
  switch_on apple
  echo "Apple sign-in: on"
else
  echo "Apple sign-in: off (APPLE_SIGN_IN is not \"true\")"
fi
