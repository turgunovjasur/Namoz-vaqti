# App appearance

Add a persisted System / Light / Dark choice in global settings. Default to system appearance. Keep the current warm paper and green identity in light mode; use dark green-tinted surfaces and light text in dark mode. Apply to every app tab and presented sheet. PDF page artwork stays original.

Use SwiftUI AppStorage and preferredColorScheme with dynamic semantic palette colors. A system-only setting would not provide manual control; separate themes per feature would be inconsistent. The global three-way choice is the implementation default for this request.

1. Add a UI regression for selecting appearance, retaining it after relaunch, and switching back while Settings is presented.
2. Add appearance values to the existing design-system file, persist the choice at the app root, and expose a segmented picker in global settings.
3. Adapt fixed app surfaces, text and selection colors. Keep white button text on sufficiently dark green fill. Widget previews should match widget content appearance.
4. Build and run the focused UI check, inspect light/dark screenshots, and run existing iOS checks.

Review focus: immediate updates inside sheets, relaunch persistence, system fallback, readable text/button contrast, no changes to user content.
