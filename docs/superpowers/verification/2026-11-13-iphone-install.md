# Physical iPhone update — 2026-11-13

- Connected iPhone 17 Pro Max, iOS 26.5; Developer Mode enabled.
- Existing app and widget provisioning profiles lacked the App Group entitlement.
  Enabled the Xcode target capability metadata and selected the existing personal
  development team for both targets in Xcode. Refreshed profiles now both contain
  `group.uz.namozvaqti.Qori`; no app capability was removed.
- Signed Debug device build succeeded with scheme Qori and team 37U86B99VG.
  Build log: `/tmp/eslatmalar-device-build.log`.
- `devicectl device install app` succeeded for `uz.namozvaqti.Qori`.
  Installed over the existing application; no uninstall or data reset performed.
- `devicectl device process launch` succeeded on the physical phone.
- Build artifact: `/tmp/eslatmalar-device-build/Build/Products/Debug-iphoneos/Qori.app`.

This verifies installation and launch, not every feature or notification delivery
on the physical device. Reminder behavior was tested separately on the simulator.
