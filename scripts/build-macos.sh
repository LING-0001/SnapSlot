#!/bin/bash
set -euo pipefail
snapslot_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$snapslot_root"
snapslot_archive=false
snapslot_universal=false
snapslot_app_store=false
while [[ "$#" != 0 ]]; do
  case "$1" in
    --archive) snapslot_archive=true ;;
    --universal) snapslot_universal=true ;;
    --app-store) snapslot_app_store=true ;;
    *) printf 'Usage: %s [--archive] [--universal] [--app-store]\n' "$0" >&2; exit 2 ;;
  esac
  shift
done
if $snapslot_app_store && $snapslot_archive; then
  printf 'App Store development builds keep an app bundle. Use your private local signing workflow for a signed PKG.\n' >&2
  exit 2
fi
snapslot_version="$(node -p "require('./release.json').version")"
snapslot_temporary="$(mktemp -d "${TMPDIR:-/tmp}/snapslot-build.XXXXXX")"
trap 'rm -rf "$snapslot_temporary"' EXIT
if [[ ! -d apps/website/node_modules ]]; then npm ci --prefix apps/website; fi
if $snapslot_app_store; then
  SNAPSLOT_APP_STORE=1 SNAPSLOT_UI_OUTPUT="$snapslot_temporary/NativeUI" node apps/native-ui/build.mjs
else
  SNAPSLOT_APP_STORE=0 SNAPSLOT_UI_OUTPUT="$snapslot_temporary/NativeUI" node apps/native-ui/build.mjs
fi
swift run --package-path apps/macos SnapSlotCoreChecks
bash scripts/check-macos-hotkeys.sh
if $snapslot_universal; then
  for snapslot_arch in arm64 x86_64; do
    if $snapslot_app_store; then
      swift build --package-path apps/macos -c release --product SnapSlot -Xswiftc -DAPP_STORE --triple "$snapslot_arch-apple-macosx13.0" --scratch-path "$snapslot_temporary/$snapslot_arch"
    else
      swift build --package-path apps/macos -c release --product SnapSlot --triple "$snapslot_arch-apple-macosx13.0" --scratch-path "$snapslot_temporary/$snapslot_arch"
    fi
  done
else
  if $snapslot_app_store; then
    swift build --package-path apps/macos -c release --product SnapSlot -Xswiftc -DAPP_STORE --scratch-path "$snapslot_temporary/store"
  else
    swift build --package-path apps/macos -c release --product SnapSlot
  fi
fi
snapslot_output="${SNAPSLOT_MAC_OUTPUT:-$snapslot_root/artifacts/macos}"
if $snapslot_app_store; then snapslot_output="${SNAPSLOT_MAC_OUTPUT:-$snapslot_root/artifacts/macos-app-store}"; fi
snapslot_app="$snapslot_temporary/RimNote.app"
mkdir -p "$snapslot_app/Contents/MacOS" "$snapslot_app/Contents/Resources" "$snapslot_output"
if $snapslot_universal; then
  snapslot_arm_bin="$(swift build --package-path apps/macos -c release --triple arm64-apple-macosx13.0 --scratch-path "$snapslot_temporary/arm64" --show-bin-path)"
  snapslot_intel_bin="$(swift build --package-path apps/macos -c release --triple x86_64-apple-macosx13.0 --scratch-path "$snapslot_temporary/x86_64" --show-bin-path)"
  lipo -create "$snapslot_arm_bin/SnapSlot" "$snapslot_intel_bin/SnapSlot" -output "$snapslot_app/Contents/MacOS/SnapSlot"
  lipo "$snapslot_app/Contents/MacOS/SnapSlot" -verify_arch arm64 x86_64
elif $snapslot_app_store; then
  snapslot_store_bin="$(swift build --package-path apps/macos -c release -Xswiftc -DAPP_STORE --scratch-path "$snapslot_temporary/store" --show-bin-path)"
  cp "$snapslot_store_bin/SnapSlot" "$snapslot_app/Contents/MacOS/SnapSlot"
else
  cp apps/macos/.build/release/SnapSlot "$snapslot_app/Contents/MacOS/SnapSlot"
fi
cp apps/macos/Info.plist "$snapslot_app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $snapslot_version" "$snapslot_app/Contents/Info.plist"
cp -R "$snapslot_temporary/NativeUI" "$snapslot_app/Contents/Resources/NativeUI"
if [[ -d apps/macos/Resources ]]; then cp -R apps/macos/Resources/. "$snapslot_app/Contents/Resources/"; fi
cp assets/brand/snapslot-icon-1024.png "$snapslot_app/Contents/Resources/BrandIcon.png"
snapslot_icon_hash="$(shasum -a 256 assets/brand/snapslot-icon-1024.png | cut -c 1-12)"
snapslot_icon="AppIcon-$snapslot_icon_hash"
swift scripts/make-icon.swift "$snapslot_temporary/AppIcon.iconset" "$snapslot_root/assets/brand/snapslot-icon-1024.png"
iconutil -c icns "$snapslot_temporary/AppIcon.iconset" -o "$snapslot_app/Contents/Resources/$snapslot_icon.icns"
/usr/libexec/PlistBuddy -c "Set :CFBundleIconFile $snapslot_icon" "$snapslot_app/Contents/Info.plist"
if $snapslot_app_store; then
  python3 - "$snapslot_app/Contents/Info.plist" <<'PY'
import plistlib,sys
path=sys.argv[1]
with open(path,'rb') as file: info=plistlib.load(file)
info['RimNoteDistribution']='app-store'
info['LSApplicationCategoryType']='public.app-category.productivity'
info['ITSAppUsesNonExemptEncryption']=False
info['NSServices']=[{'NSMenuItem':{'default':'Collect in RimNote'},'NSMessage':'collectNote','NSPortName':info['CFBundleName'],'NSSendTypes':['public.utf8-plain-text'],'NSRequiredContext':{}}]
with open(path,'wb') as file: plistlib.dump(info,file)
PY
  codesign --force --sign - --entitlements apps/macos/AppStore.entitlements "$snapslot_app"
else
  codesign --force --deep --sign - "$snapslot_app"
fi
codesign --verify --deep --strict "$snapslot_app"
if $snapslot_archive; then
  /usr/bin/ditto -c -k --sequesterRsrc --keepParent "$snapslot_app" "$snapslot_temporary/SnapSlot-macOS.zip"
fi
# Publish only after the replacement is built and verified. Formats are exclusive:
# local builds keep the app; CI builds keep the ZIP.
rm -rf "$snapslot_output/SnapSlot.app" "$snapslot_output/RimNote.app" "$snapslot_output/SnapSlot-macOS.zip" "$snapslot_output/AppIcon.iconset"
if $snapslot_archive; then
  mv "$snapslot_temporary/SnapSlot-macOS.zip" "$snapslot_output/SnapSlot-macOS.zip"
  printf '\nBuilt: %s\n' "$snapslot_output/SnapSlot-macOS.zip"
else
  mv "$snapslot_app" "$snapslot_output/RimNote.app"
  printf '\nBuilt: %s\nRun: open "%s"\n' "$snapslot_output/RimNote.app" "$snapslot_output/RimNote.app"
fi
