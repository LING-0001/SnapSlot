#!/usr/bin/env python3
"""Read-only validation of the Mac App Store sandbox variant."""
import argparse
from pathlib import Path
import plistlib
import re
import subprocess

ROOT = Path(__file__).resolve().parent.parent
BUNDLE_ID = "app.snapslot.desktop"


def run(*args):
    return subprocess.check_output(args, stderr=subprocess.PIPE)


def validate_app(app):
    with (app / "Contents/Info.plist").open("rb") as file:
        info = plistlib.load(file)
    if info.get("RimNoteDistribution") != "app-store" or info.get("CFBundleIdentifier") != BUNDLE_ID:
        raise ValueError("Build with scripts/build-macos.sh --app-store before packaging")
    entitlements = plistlib.loads(run("codesign", "--display", "--entitlements", ":-", str(app)))
    for key in ("com.apple.security.app-sandbox", "com.apple.security.network.client", "com.apple.security.files.user-selected.read-only"):
        if entitlements.get(key) is not True:
            raise ValueError(f"Missing required App Store capability: {key}")
    permitted = {"com.apple.security.app-sandbox", "com.apple.security.network.client", "com.apple.security.files.user-selected.read-only",
                 "com.apple.application-identifier", "com.apple.developer.team-identifier"}
    if set(entitlements) - permitted:
        raise ValueError("Unexpected signing entitlement in App Store build")
    binary = app / "Contents/MacOS/SnapSlot"
    imports = run("nm", "-u", str(binary)).decode()
    if re.search(r"AXUIElement|AXIsProcessTrusted|CGEventPost|CGEventCreateKeyboardEvent", imports):
        raise ValueError("Cross-app Accessibility/input APIs remain in the store binary")
    if b"https://api.github.com/repos/" in binary.read_bytes():
        raise ValueError("External update endpoint remains in the store binary")
    ui = app / "Contents/Resources/NativeUI"
    if re.search(r'type:["\']checkUpdates["\']', (ui / "desktop.js").read_text()):
        raise ValueError("External update command remains in the store UI")
    with (app / "Contents/Resources/PrivacyInfo.xcprivacy").open("rb") as file:
        manifest = plistlib.load(file)
    if manifest.get("NSPrivacyTracking") is not False:
        raise ValueError("Unexpected privacy tracking declaration")
    for locale in ("en", "zh-Hans", "zh-Hant", "ja", "ko", "es"):
        if not (ui / "privacy" / f"{locale}.html").is_file():
            raise ValueError("A localized offline privacy policy is missing")
    if ": com.apple.quarantine:" in run("xattr", "-lr", str(app)).decode():
        raise ValueError("App Store payload contains quarantined files; clean the build copy before signing")
    run("codesign", "--verify", "--deep", "--strict", str(app))
    return info



if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app", type=Path, default=ROOT / "artifacts/macos-app-store/RimNote.app")
    args = parser.parse_args()
    validate_app(args.app)
    print("App Store sandbox, binary API boundary, offline UI and privacy resources verified.")
