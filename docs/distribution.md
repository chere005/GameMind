[GameMind](../README.md) · [How to play](play.md) · [Build and test](development.md)

# Install and update

[Download GameMind](https://seancheren.com/installers/) or [play in a browser](https://seancheren.com/gamemind/).

**Windows.** Run `GameMind-<version>-windows-x64-setup.exe`. It installs for the current user only (no admin) to `%LOCALAPPDATA%\Programs\GameMind`, adds a Start menu shortcut (in a shared `GameMind` folder with the other games, `Start > GameMind > GameMind`) and an entry in Settings > Apps, and upgrades in place over an older bare `GameMind.exe` in that folder. Uninstalling removes the program and the shortcut (and the `GameMind` Start folder once it is empty), never saves or settings (they live in the user data folder). `/S` installs silently, `/D=<folder>` picks the folder, `/UPDATE` starts the app again afterwards. A running copy is asked to close first. The setup is not code-signed, so SmartScreen may ask once.

**Mac.** The zip holds the notarized app; drag it to `/Applications`.

**Updates (Windows, Mac and Linux; never the web build or iOS).** At launch and every 6 hours the app reads `https://seancheren.com/gamemind/downloads/release.json`. A newer version shows a small bar at the bottom, "Update to X.Y.Z", with Install and Later (Later hides it until the next launch); play is never blocked. Install downloads `SHA256SUMS.txt` and `SHA256SUMS.txt.sig`, checks the signature with the public key built into the app, downloads the setup (Windows), the zip for this Mac's architecture or the tar.gz for this Linux's, and checks its SHA-256 against the signed list. Any failure shows a short message and runs nothing. Windows then runs the setup with `/S /UPDATE` and quits; on the Mac the app unzips, checks `codesign --verify --deep --strict` and that the Team ID equals the running app's, and a detached script swaps the `.app` after the app exits (old aside, new in, old deleted; old back if anything fails) and reopens it. On Linux the app untars and a detached script copies the folder's files (`UpdateCheck.linux_plan`: binary, .desktop, icon, README, notices) in beside the old ones after the app exits, swaps them (old back if anything fails) and starts it again. Downloads sit in the user cache folder and are deleted for good afterwards. `MIND_UPDATE_FEED` points the check at another feed (tests; plain http only on 127.0.0.1). Without `data/update-key.pub.pem` in the build no update is ever offered.

**The key.** The lane signs `SHA256SUMS.txt` with the original RSA-3072 updater key in `~/.mindgames/update-key.pem` or `$MIND_UPDATE_KEY`. When moving release machines, restore the existing private key outside all repositories. The lane checks it against `data/update-key.pub.pem`. Changing that public key breaks updates for installed copies.

## Platforms

| Platform | Where | Built by |
|---|---|---|
| Web | https://seancheren.com/gamemind/ | `tools/dtp.sh` |
| Mac, Apple silicon and Intel | `/gamemind/downloads/GameMind-<version>-macOS-arm64.zip` and `-macOS-x86_64.zip` (each cut from one universal app, notarized and stapled); the universal app is installed in `/Applications` | `tools/dtp.sh` |
| Windows (x86_64) | `/gamemind/downloads/GameMind-<version>-windows-x64-setup.exe` (per-user installer, no admin, unsigned) and `-windows-x64.zip` (one exe, kept for compatibility) | `tools/dtp.sh` |
| Linux, x86_64 and arm64 | `/gamemind/downloads/GameMind-<version>-linux-x86_64.tar.gz` and `-linux-arm64.tar.gz`: a `GameMind/` folder with the binary (pck embedded), `GameMind.desktop`, `GameMind.png`, `README.txt` (run `./GameMind`) and `COPYRIGHT.txt`; packaged and checked by `tools/linux.sh` | `tools/dtp.sh` |
| iPhone | installed on the paired phone | `tools/ios.sh`, run last by `tools/dtp.sh` |
| App Store | App Store Connect build (Distribution-signed .ipa) | `tools/appstore.sh --version X.Y.Z --upload` |

An edition has the same rows under its own slug and file names: `tools/dtp.sh --edition <overlay>` builds them and `tools/ios.sh --edition <overlay>` the iPhone app.

The downloads are listed on seancheren.com/installers/ from `/gamemind/downloads/release.json`, which also lists `SHA256SUMS.txt` and its signature `SHA256SUMS.txt.sig`.

## Release

Run `tools/dtp.sh --check-signing` on any branch to check the Keychain, read notarization history and compare the updater key before building. This performs no signing, upload or deployment. Add `--edition <overlay>` for an edition. Private editions only require the Mac identity.

On a Mac with a deploy lock, set `DEPLOY_LOCK_ON` (the file that exists while it is on) and `DEPLOY_LOCK_PUSH` (its upload command) in the environment or the untracked machine settings; the lane then publishes through it and never over SSH.

`tools/signing.sh` selects one valid Developer ID Application certificate. Pin its fingerprint or full name with `MIND_SIGN_IDENTITY` (then `CODESIGN_IDENTITY`, then `MAC_SIGN_IDENTITY` in priority order). Selection must be unique and match `APPLE_TEAM_ID` when set. Both Mac downloads and the local universal build use the same fingerprint. The iOS build inherits the team and uses Apple Development. Set `MIND_BUILD_AREA` to the mounted APFS build volume for Xcode if it differs from the default.

Both downloads use the same notarytool Keychain profile (`MIND_NOTARY_PROFILE`, then `NOTARY_PROFILE`, default `DisplayMind`). The lane validates each stapled ticket and checks the signature before packaging. `tests/signing.sh` exercises selection and preflight with local fixtures.

`tools/dtp.sh [--edition <overlay>]` (GameMind without one), from a clean `main` (and a clean overlay). Bump `config/version` in `project.godot` first (every release is a minor: `x.y.0`); the tag is that version. The lane stages the app with `tools/stage.py` in a temp folder and does every step below from the stage, which it deletes at the end; a stage with `tests/edition.gd` (an edition's own checks) runs that too. Only the GameMind run tags and pushes. An edition ships the same version from the same `main` to its own slug and `/Applications/<Name>.app`. A private edition (`"private": true` in its `edition.json`, which also removes `data/update-key.pub.pem` so the updater never fetches anything) publishes nothing: no web build, downloads, feed or installers row; it installs `/Applications/<Name>.app` and the iPhone app and tags its overlay repo with the version.

1. Runs the tests.
2. Exports the `Web` and `macOS` presets from `export_presets.cfg` into `build/` (ignored by git and, through `.gdignore`, by Godot).
3. Writes Godot's and the fonts' licence notices to `COPYRIGHT.txt` and ships them with both builds.
4. Signs the universal (Apple Silicon and Intel) Mac app with the Developer ID certificate. It is not notarized: it is installed on this Mac, not distributed.
5. Publishes the web build to https://seancheren.com/gamemind/ (an edition: its slug): uploads beside the live folder, checks it on the host, swaps, keeps one previous copy, then checks that the site serves the bytes just built.
6. Installs the Mac app in `/Applications`, tags, and pushes `main` with the tag.

The lane also builds the Windows setup with `makensis` and signs `SHA256SUMS.txt` (see Install and updates).

The web build is a single-threaded PWA, so it needs no special headers and can be added to an iPhone Home Screen. Its loading page is theme-coloured and shows a thin progress bar only after 1.5 s.

For the iPhone, `tools/ios.sh [--edition <overlay>] [build dir]` stages the app, exports the `iOS` preset (an Xcode project), checks that its Info.plist sets `ITSAppUsesNonExemptEncryption` to false (Godot 4.6's iOS template already does, so uploads skip the export-compliance question; the preset does not add it a second time), patches the launch screen to a `LaunchBackground` colour set (#0f1115 dark, #f6f5f2 light), adds tap to share (`export/ios/tap-share.swift` in place of the template's empty `dummy.swift`, a call to it in `dummy.cpp`, and the app's slug as its URL scheme), builds it with the Apple Development identity and installs it on every paired device that already has the app. The default build dir is in the ClaudeDev build image (`~/Library/Developer/ClaudeDev/<App>/ios`, an APFS image from Big Music's `CLAUDIO` folder); the script refuses to run when it is not attached. `--patch-only` stops after the export and the patch.

Exports need Godot's export templates for the editor's exact version (Web, macOS, iOS) in `~/Library/Application Support/Godot/export_templates/`.

## App Store

The App Store stage uses the registered iOS bundle ID `com.seancheren.gamemind`. Ordinary development installs and the desktop app retain `com.seancheren.sudokumind`. The store app gets its own sandbox, so existing test progress stays with the test app.

The website and the App Store carry the same version number, started again at 2.0.0 on December 29, 2026 (the website had reached 2.9.0). Test builds in between keep numbers of their own and never go to seancheren.com. `tools/appstore.sh` takes its number from `--version`, not from the project. Use `tools/appstore.sh --version 1.0.0 --plan` to preview the iPhone and iPad version and tag. Add `--check` instead of `--plan` to verify the local build tools without signing or uploading. Run `bash tests/store-version.sh` to check the separation. Record the tag `app-store/ios/X.Y.Z` in private release history on the shipped commit only after the version is live. Archiving, uploading and TestFlight do not create tags. Website installers retain the existing bare version tags and project version.

Private editions cannot use this lane. For the App Store, `tools/appstore.sh --version X.Y.Z [--edition <overlay>] [--plan | --check | --upload]` runs `tools/ios.sh --patch-only` into `$MIND_BUILD_AREA/<App>/appstore` on the APFS build image, archives it with the build number set to the UTC time (`yymmdd.HHMM`, so every upload is higher; the marketing version comes from `--version` in the disposable iOS stage only), checks the archived Info.plist (bundle ID, build number, `ITSAppUsesNonExemptEncryption` false) and exports a Distribution-signed `.ipa` with Xcode's automatic signing (`method` app-store-connect). `--upload` sends it to App Store Connect instead of writing the `.ipa`; that needs the app record to exist there. The team ID comes from the keychain, as in `tools/ios.sh`. The Distribution certificate and profile come from an Apple ID signed in to Xcode (Admin role) or, without one, an App Store Connect API key: `ASC_KEY_ID`, `ASC_ISSUER_ID` and the key at `~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8` (never in a repo). The archive itself is development-signed because Godot's Release identity conflicts with automatic signing; the export re-signs it.

Exports need Godot's export templates for the editor's exact version (Web, macOS, iOS) in `~/Library/Application Support/Godot/export_templates/`.

## Android download

`tools/android.sh build <new folder>` makes `GameMind-<version>-android.apk` (Android 7 or newer, ARM 32 and 64 bit, no permissions) with Godot 4.8's own Android template, signs it with GameMind's Android key and verifies it. `tools/dtp.sh` runs it and publishes the file beside the other downloads. It needs `ANDROID_HOME`, `JAVA_HOME` and the key; `tools/android.sh check` says what is missing. The app does not update itself: people install a newer APK over the old one, which works only while the key stays the same.

## Google Play

`python3 -IB tools/play.py --version 1.0.0 --code 1 --plan` previews a separate Android version. Increment the version code on each upload. Confirm the package name before first use. Only record `google-play/android/X.Y.Z` in private history after publication. Staging, testing and uploading never tag a release.

`tools/android.sh bundle <new folder> [code]` builds the Android App Bundle, signs it with GameMind's Android key and checks the signature. The version code defaults to the download's (2.0.0 is 20000). It needs Godot 4.8's Android source template, JDK 17 and an Android SDK with platform 36, build tools 36.0.0 and NDK 27.1.12297006, in `~/Library/Android/sdk` or `$GAMEMIND_PLAY_SDK`. The disposable project uses Android API 36 and disables backups and Internet access. `tools/play.py --stage` makes that project alone; test it with `python3 -IB tests/play-version.py "$TEMPLATE"`.

Give Play App Signing the same key as the download's, before the first release: only then can the website's app and the Play app update each other. Before uploading, run `bundletool validate`, and check with `zipalign -c -P 16 4` that the APKs `bundletool build-apks` makes from it support 16 KB pages. An old bundletool aligns them to 4 KB whatever the bundle asks for; 1.18.1 is right. Nothing here uploads.

## Runtime source notices

The Attribution screen includes the [Mozilla CA bundle in Godot 4.8](https://github.com/godotengine/godot/blob/4.8-stable/thirdparty/certs/ca-bundle.crt) under MPL-2.0. Update the link and its test when the export templates change. The same screen lists the engine and component licenses, FreeType, Source Sans 3, SCOWL and, on Apple platforms, MoltenVK and its [cereal dependency](https://github.com/KhronosGroup/MoltenVK/blob/v1.2.9/ExternalRevisions/cereal_repo_revision). Preserve the full upstream notice in `data/LICENSE-cereal.txt`. Android staging copies the C++ runtime license from `tools/LICENSE-android.txt` to the data directory. Reconcile it with the native and Gradle release dependencies whenever the template changes. The web release adds the Emscripten, Node.js and musl notices in `tools/LICENSE-web.txt` after packaging the desktop apps.
