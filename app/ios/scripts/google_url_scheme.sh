#!/bin/sh
# Xcode build phase "Google sign-in return address" (docs/auth.md).
#
# Google's sheet comes back to the app through a URL scheme: the iPhone client id written
# backwards. This takes it from --dart-define=GOOGLE_IOS_CLIENT_ID and writes it into the built
# app's Info.plist, so the id is given in one place and is not in the repo. Without the define
# nothing changes, and the app shows no Google button on iPhone.
set -e
PLIST="${TARGET_BUILD_DIR}/${INFOPLIST_PATH}"
ENTRY=":CFBundleURLTypes:0:CFBundleURLSchemes:0"

# Flutter hands the --dart-define values to Xcode as base64, separated by commas.
id=""
OLD_IFS=$IFS
IFS=','
for define in $DART_DEFINES; do
  pair=$(printf '%s' "$define" | base64 --decode 2>/dev/null || true)
  case "$pair" in
    GOOGLE_IOS_CLIENT_ID=*) id="${pair#GOOGLE_IOS_CLIENT_ID=}" ;;
  esac
done
IFS=$OLD_IFS
[ -n "$id" ] || exit 0

current=$(/usr/libexec/PlistBuddy -c "Print $ENTRY" "$PLIST" 2>/dev/null || true)
case "$current" in
  ng.joina.joina.google-not-set | com.googleusercontent.apps.*) ;;
  *)
    echo "error: the first URL type in Info.plist is not the Google sign-in entry any more (found '$current'). Keep it first, or update ios/scripts/google_url_scheme.sh."
    exit 1
    ;;
esac

reversed=$(printf '%s' "$id" | awk -F. '{ for (i = NF; i > 0; i--) printf "%s%s", $i, (i > 1 ? "." : "") }')
/usr/libexec/PlistBuddy -c "Set $ENTRY $reversed" "$PLIST"
echo "Google sign-in return address set from GOOGLE_IOS_CLIENT_ID."
