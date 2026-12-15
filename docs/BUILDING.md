# Build Ruzzhound

You need Xcode 27 or newer, [XcodeGen](https://github.com/yonaskolb/XcodeGen) and, to run the filter, a paid Apple Developer account.

## Unit tests

```sh
cd Core && swift test
```

## Development build

1. In `project.yml`, change `DEVELOPMENT_TEAM` and both bundle identifiers to your own. Change the same names in `Core/Sources/RuzzhoundCore/Identity.swift` and `Config/`.
2. Build:

```sh
xcodegen generate
xcodebuild -project Ruzzhound.xcodeproj -scheme Ruzzhound -configuration Debug \
  -derivedDataPath .build/dd -allowProvisioningUpdates build
```

3. Copy `Ruzzhound.app` from `.build/dd/Build/Products/Debug` to `/Applications` and open it. macOS refuses network filters from any other folder.

A development build only runs on Macs registered in your developer account. It is not a release.

Debug builds accept test commands, for example `Ruzzhound.app/Contents/MacOS/Ruzzhound --debug-status`. See `App/DebugCommands.swift`. Release builds do not contain them.

## Release

1. Run `scripts/release-setup.sh` once. It creates a signing keychain for Ruzzhound.
2. On developer.apple.com create two **Developer ID** profiles, for the app and for the filter, with the Network Extensions capability. Save them in `signing/` (see the top of `scripts/build-release.sh`).
3. Run `scripts/refresh-lists.sh` and commit.
4. Run `scripts/build-release.sh 1.0.0`. It tests, builds, signs, notarizes and writes `Ruzzhound.dmg` with its checksum.

Signatures and timestamps differ between two builds of the same commit. The code and the lists do not depend on anything outside the repository.
