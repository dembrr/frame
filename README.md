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

FRAME-01 and FRAME-02 are accepted. FRAME-03 through FRAME-09 are implemented candidates pending owner verification; each stage records what was checked and what remains manual in ROADMAP.md. See [FRAME-09 validation](docs/FRAME-09-validation.md) for automated check commands and the manual acceptance checklist.

Implementation is local and native with no external runtime dependencies or network services. Screen recording permission is requested only when capture starts. The current Release candidate is built locally at `build/Build/Products/Release/Frame.app`; distribution signing is deferred.
