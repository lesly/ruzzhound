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

Only the maintainer can do this, because it needs the project's signing identity and update key.

1. Run `scripts/refresh-lists.sh`, write `release-notes/<version>.md`, and commit. If a screen changed, make the pictures again with `scripts/make-pictures.py`.
2. Run `scripts/build-release.sh <version>`. It tests, builds, signs, notarizes, and makes `Ruzzhound.dmg` and the signed update feed.
3. Install that DMG and try it.
4. Push the commit, then run `scripts/build-release.sh <version> --publish`. It first scans the DMG with the antivirus engines of VirusTotal (`scripts/virus-scan.sh`) and stops if one raises an alert. A published release is locked: its files cannot be changed or deleted.

The script's first lines list the keychain, key and profiles it expects. `scripts/release-setup.sh` creates a keychain for a new maintainer. If you fork Ruzzhound, also change `extraURL` in `DatabaseUpdater.swift`, and the update address and key in `Config/App-Info.plist`.

Signatures and timestamps differ between two builds of the same commit. The code and the lists do not depend on anything outside the repository, except Sparkle 2.10.0, which is pinned in `project.yml`.
