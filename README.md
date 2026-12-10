# Frame

A minimal native macOS screenshot utility.

**Simplicity. Speed. Native experience.**

## Requirements

- macOS 26 or later
- Xcode with macOS 26 SDK and Swift 6 support
- Apple Silicon is the primary development target.

## Build

Open `Frame.xcodeproj` in Xcode and select the shared Frame scheme, or run:

```sh
xcodebuild -project Frame.xcodeproj -scheme Frame -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath build build
open build/Build/Products/Debug/Frame.app
```

Release: replace Debug with Release in both commands.

Frame starts in the menu bar without a Dock icon. Select Settings… to open the settings window, and Quit Frame to terminate.

## Status

FRAME-01 implementation candidate. macOS compilation and runtime checks are pending on the owner's Mac. No capture functionality is implemented yet.

The authoritative product requirements are SPEC.md (provided by the owner; exact source must be added before acceptance). See ROADMAP.md for stage gates.

No external runtime dependencies, network services or additional permissions.
