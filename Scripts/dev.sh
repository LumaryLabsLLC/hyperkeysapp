#!/bin/zsh
set -euo pipefail

ROOT=${0:A:h:h}
DERIVED="$ROOT/build/dev"
APP="$DERIVED/HyperKeys Dev.app"
PROD_ID=com.hyperkeys.app
PROD_APP=${HYPERKEYS_PROD_APP:-/Applications/HyperKeys.app}
DEV_ID=com.hyperkeys.app.dev
PROD_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/hyperkeys"
DEV_XDG="$HOME/.config/hyperkeys-dev"

usage() {
  cat <<EOF
Usage: Scripts/dev.sh <command>

  build      Build "HyperKeys Dev.app" ($DEV_ID), signed with your Apple Development certificate
  copy       Copy production settings into the dev app ($DEV_XDG/hyperkeys/config.json and defaults)
  dev        Quit production HyperKeys and start the dev build
  prod       Quit the dev build and start production HyperKeys
  status     Show which one is running

Set HYPERKEYS_SIGN_IDENTITY to pick a certificate other than your first Apple Development one,
and HYPERKEYS_PROD_APP if production HyperKeys isn't at /Applications/HyperKeys.app.
EOF
}

is_running() {
  [[ $(osascript -e "application id \"$1\" is running") == true ]]
}

quit_app() {
  is_running "$1" || return 0
  osascript -e "tell application id \"$1\" to quit"
  for _ in {1..50}; do
    is_running "$1" || return 0
    sleep 0.1
  done
  echo "› $1 didn't quit" >&2
  exit 1
}

build() {
  local identity=${HYPERKEYS_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ { print $2; exit }')}
  [[ -n $identity ]] || { echo "› No Apple Development certificate found" >&2; exit 1 }

  echo "› Building"
  xcodebuild build \
    -workspace "$ROOT/HyperKeys.xcworkspace" -scheme HyperKeys -configuration Debug \
    -derivedDataPath "$DERIVED" CODE_SIGNING_ALLOWED=NO -quiet

  rm -rf "$APP"
  mv "$DERIVED/Build/Products/Debug/HyperKeys.app" "$APP"
  local plist="$APP/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string "$DEV_ID" "$plist"
  plutil -replace CFBundleName -string "HyperKeys Dev" "$plist"
  plutil -replace CFBundleDisplayName -string "HyperKeys Dev" "$plist"

  echo "› Signing with $identity"
  codesign --force --deep --sign "$identity" --entitlements "$ROOT/Config/HyperKeys.entitlements" "$APP"
  echo "› $APP"
}

copy_settings() {
  [[ -f $PROD_CONFIG/config.json ]] || { echo "› No production config at $PROD_CONFIG/config.json" >&2; exit 1 }
  quit_app "$DEV_ID"
  mkdir -p "$DEV_XDG/hyperkeys"
  for entry in "$HOME"/.config/*(N); do
    [[ ${entry:t} == hyperkeys || $entry == $DEV_XDG ]] || ln -sfn "$entry" "$DEV_XDG/${entry:t}"
  done
  cp -L "$PROD_CONFIG/config.json" "$DEV_XDG/hyperkeys/config.json"
  defaults export "$PROD_ID" - | defaults import "$DEV_ID" -
  defaults delete "$DEV_ID" com.hyperkeys.permissionsGranted 2>/dev/null || true
  echo "› Copied $PROD_CONFIG/config.json and $PROD_ID defaults to the dev app"
}

start_dev() {
  [[ -d $APP ]] || build
  [[ -f $DEV_XDG/hyperkeys/config.json ]] || copy_settings
  quit_app "$PROD_ID"
  quit_app "$DEV_ID"
  open --env "XDG_CONFIG_HOME=$DEV_XDG" "$APP"
  echo "› HyperKeys Dev is running"
}

start_prod() {
  quit_app "$DEV_ID"
  open "$PROD_APP"
  echo "› HyperKeys is running"
}

status() {
  is_running "$PROD_ID" && echo "› Production HyperKeys is running" || echo "› Production HyperKeys is stopped"
  is_running "$DEV_ID" && echo "› HyperKeys Dev is running" || echo "› HyperKeys Dev is stopped"
}

case ${1:-} in
  build) build ;;
  copy) copy_settings ;;
  dev) start_dev ;;
  prod) start_prod ;;
  status) status ;;
  *) usage; exit 1 ;;
esac
