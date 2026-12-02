#!/bin/bash
set -euo pipefail
simulator_id="${1:?Usage: bash ios/scripts/check-shared-prayer-cache.sh SIMULATOR_UDID APP_BUNDLE}"
app_bundle="${2:?Pass the signed Qori.app bundle}"
repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
check_dir="$(mktemp -d /tmp/yordamchi-shared-cache-checks.XXXXXX)"
trap 'rm -rf "$check_dir"' EXIT
cd "$repo_root"
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
architecture="$(uname -m)"
# Simulator entitlements live in the Mach-O section, not its (often empty) signing blob.
python3 - "$app_bundle" "$check_dir" "$architecture" <<'PYENT'
from pathlib import Path
import plistlib, subprocess, sys
app, dest, architecture = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
for role, bundle in [("app", app), ("widget", app / "PlugIns/QoriWidget.appex")]:
    info = plistlib.loads((bundle / "Info.plist").read_bytes())
    dump = subprocess.check_output(["xcrun", "otool", "-arch", architecture, "-X", "-s",
                                    "__TEXT", "__entitlements", str(bundle / info["CFBundleExecutable"])], text=True)
    data = bytearray()
    for line in dump.splitlines():
        for word in line.split()[1:]:
            chunk = bytes.fromhex(word)
            data.extend(chunk[::-1] if len(word) == 8 else chunk)
    entitlements = plistlib.loads(bytes(data).rstrip(b"\0"))
    assert entitlements.get("com.apple.security.application-groups"), role + " lacks App Group entitlement"
    (dest / (role + ".plist")).write_bytes(plistlib.dumps(entitlements))
PYENT
for role in app widget; do
    xcrun --sdk iphonesimulator swiftc -module-cache-path "$check_dir/module-cache" \
        -target "$architecture-apple-ios16.0-simulator" -sdk "$sdk" \
        -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __entitlements -Xlinker "$check_dir/$role.plist" \
        ios/Shared/Modules/AppModules.swift ios/Shared/Prayer/PrayerSchedule.swift ios/Shared/Prayer/PrayerScheduleCache.swift \
        ios/Tests/SharedPrayerCacheChecks.swift -o "$check_dir/$role"
    # Match Xcode simulator signing: entitlements are embedded above, signing blob stays empty.
    codesign --force --sign - "$check_dir/$role"
done
probe_slug="shared-probe-$(uuidgen)"
xcrun simctl spawn "$simulator_id" "$check_dir/app" write "$probe_slug"
xcrun simctl spawn "$simulator_id" "$check_dir/widget" read "$probe_slug"
