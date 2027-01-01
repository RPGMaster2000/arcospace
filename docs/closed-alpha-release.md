# Closed alpha releases

Use a clean checkout of the reviewed commit. Keep the existing playtest and debug workflows for their original purposes. This pipeline does not publish releases, invite testers or change Drive permissions.

## First run

Install Git and 64-bit Python 3.13. Use the reviewed clean checkout; do not build from an unrelated worktree or discard changes to make the tree clean.

### Convenient local release menu

On Windows double-click `Release.cmd` (or run it directly in CMD). With no arguments it dispatches the **protected owner-private cloud alpha matrix** from the PC: Windows ZIP, signed Android APK, and macOS-built iOS. If all protected Apple signing secrets are configured, iOS is a signed IPA; if none are configured, iOS is an **unsigned simulator ZIP, not installable on an iPhone**. Partial Apple configuration blocks dispatch. The launcher checks the owner account, exact reviewed main commit and required secret names (never secret values) before dispatch.

For the local menu use `Release.cmd /menu`. Choose Windows, Android, both, separate owner-only audition, public smoke, or explicit cloud matrix. On a provisioned Mac run `./Release.sh` (or `python3 tools/alpha_launcher.py`) for simulator and local signed iOS builds. None publishes a release, invites a tester, installs an app, creates a signing key or changes Git history. Cloud alpha packages and their reports go only to the owner's already-configured private Drive; local builds stay local.

The menu reads the exact committed contract and checks the clean commit again before and after each build. It searches Downloads and existing output folders in `~/Arcospace-builds` for the expected versioned bundle filename and verifies its SHA-256. If the bundle isn't present, the menu can prepare it offline from the exact pinned source ZIPs in Downloads or a directory you select; wrong names/hashes stop the operation. Mixed individual sources still use the explicit preparation command below. Owner audition packages are distinct and never distributable. A paired Windows/Android build uses the same commit, contract and bundle, and stops if any pin changes or any stage fails.

For Android, the existing owner key must be at `~/Arcospace-signing/arcospace-alpha.jks` with alias `arcospace-alpha`. The menu looks for JDK 17 and Android SDK 36 in common locations (prefer setting `JAVA_HOME` and `ANDROID_HOME` explicitly). The password prompt is hidden and never stored. Keytool first verifies the exact certificate digest against the contract and uses a discarded local CSR to prove the same password unlocks the private key. The signing key and password are passed to only the relevant Android child process; they are never command arguments or build reports. The launcher does not download the Android SDK, generate credentials or replace a key. On Mac, install/select Xcode; a signed IPA still needs the existing Apple team and installed provisioning profile via `ARC_APPLE_TEAM` and `ARC_APPLE_PROFILE`.

The menu prints the actual completed package path and keeps the reports and checksums beside it in `~/Arcospace-builds`. Review the physical-device sign-off below before sharing compiled packages. No asset ZIP should ever be sent to a tester.

GitHub CLI (`gh`) must already be configured for the default cloud action; the local menu also offers public smoke and the owner-private alpha matrix. Public smoke uses no private inputs and delivers only logs; the alpha matrix delivers compiled packages and reports only to the configured private Drive. The workflow verifies the exact selected main commit before building; if main changes, it fails rather than testing another revision. The protected owner environment setup is described below.

For the original noninteractive public Windows smoke from the repository root, use:

```powershell
python tools/alpha_release.py build
```

This downloads the official Godot 4.7.2 stable editor and matching TPZ (allow several GB of temporary space), checks both SHA-256 values, stages the exact Git archive in a temporary directory, imports, exports and checks the portable ZIP. To reuse verified local downloads add `--editor C:\tools\Godot_v4.7.2-stable_win64.exe.zip --templates C:\tools\Godot_v4.7.2-stable_export_templates.tpz`. Use the platform-specific editor ZIP on other hosts. No Python packages or pre-existing editor settings are required.

The default output is a fresh directory under `~/Arcospace-builds`. Use `--out` for another private directory outside the checkout. The package name includes version, build, commit prefix, profile and target. Keep `report.json`, `SHA256SUMS` and `build.log` together. The Windows ZIP contains the EXE, PCK, runtime DLLs if present and notices. Extract everything before launching. The smoke launches the actual executable headlessly in a fresh user profile, then uses the pinned editor with that same PCK to drive the shipped Starfront start and Continue regression. A passing smoke says nothing about rendered frame rate.

| Profile | Inputs and allowed use |
| --- | --- |
| `public` (default) | Git only. Local Windows smoke, unsigned Android package inspection and iPhone simulator testing. Internal verification only. No private credentials or uploads. |
| `audition` | Explicit owner-only manifest and separate ZIP. Includes normal GDC effects and owner-only music preview. Never distribute. |
| `alpha` | Only approved derivatives, including standard GDC SFX, and reviewed tracked soundtrack. Candidate for tester distribution after platform sign-off. |

The current 0.1.0 closed-alpha contract starts at build **300**, above the last inspected Android debug build 289. The new owner-confirmed signing certificate is pinned (only the public fingerprint). Older debug APKs used temporary signing keys and cannot be updated in place; back up any existing saves before changing installations. The initial pinned asset bundles were prepared offline from four checksum-verified owner-private source ZIPs: `alpha` v2 contains 237 Playswap planet and PoI derivatives plus 167 mapped Sonniss GDC takes; the retired ground fanfare is excluded. Both may be synchronized into packaged games, not redistributed as loose assets. `audition` v1 remains byte-identical with 414 runtime files including the owner-only music preview. The tracked soundtrack is deliberately empty. Both profiles fail closed if assets or hashes differ. Never distribute the source or prepared asset ZIPs; keep them private and distribute only reviewed compiled packages. Physical Android/iOS device verification and signing credentials remain separate gates.

The current `alpha` bundle is `arcospace-alpha-assets-v2.zip` in the existing private asset library. Use the same three original art/SFX ZIPs in Downloads or let the launcher locate the pinned v2 bundle. Normal Android Godot editor export likewise includes installed approved GDC sound effects automatically; run your ordinary `arc` update. No audition command or developer unlock is needed for sound effects. Music is still owner-only. For a first owner-only local audition, put the four existing source overlay ZIPs in a single directory and run `python tools/alpha_release.py prepare --profile audition --source-archives D:\Vault`. The generated ZIP must match the pinned audition SHA-256; pass it directly as `--bundle` to the build. The online source preparation step intentionally requires actual Drive version metadata (not available for the initial offline snapshot); when enabling live preparation, review/record source versions and increment the bundle version before preparing and pinning new bytes. The existing pinned alpha build can be downloaded by hash without those source-version credentials once the owner configures the Drive connection.

## Prepare Asset Bundle

1. Keep raw purchases, receipts and working files in the owner's private library. Produce only the runtime derivatives. Use [the existing planet installer](../tools/install_playswap_planets.py) and [PoI installer](../tools/install_playswap_poi.py) locally if starting from the purchased sources. Reuse existing derivative ZIPs as described in the next section, or upload only selected individual derivatives to private Drive for automated preparation. Keep the approval evidence separately. Never commit the derivatives, OAuth credentials or generated ZIP.
2. In [release/contract.json](../release/contract.json) choose `bundles.alpha` or `bundles.audition`. Each list is complete and independent. For a change increment that profile's numeric string `version`, clear its bundle `sha256`, review the redistribution terms and add one entry per required file. Include any dependencies. Use immutable binary files the owner controls. The following illustrates the fields with placeholders.

```json
{
  "id": "DRIVE_BINARY_FILE_ID",
  "source_version": "3",
  "path": "private/planets/playswap/map/terra-colour.jpg",
  "sha256": "<64 lowercase hex characters>",
  "status": "approved",
  "license": "<license name, version and review reference>",
  "attribution": "<exact required credit and license text>"
}
```

3. Use the Drive API file metadata fields `id,version,sha256Checksum` for that specific file. Cross-check locally with `(Get-FileHash -Algorithm SHA256 <file>).Hash.ToLowerInvariant()`. Drive version is a decimal string. Metadata or byte changes require a new review. File IDs become public in this repository. Only list opaque IDs for access-controlled files the owner approves for this purpose. No share links. Use `owner-only` for audition-only entries. Only promote a mapped effect after positive license and owner approval; never relabel an unapproved take.
4. Commit the inventory. After review on main, manually run **Prepare Asset Bundle** for the selected profile, or run `python tools/alpha_release.py prepare --profile alpha --upload` with the owner environment locally. The job fetches each specified binary by ID and checks owner privacy, version and SHA-256 before accepting it. It never enumerates and downloads raw packs. The output is `arcospace-alpha-assets-vN.zip` and a matching JSON sidecar in the existing library. Audition uses a different prefix. The ZIP uses fixed metadata, sorted names, stored bytes, embedded manifest and attribution. The sidecar includes its overall SHA-256. Existing names may only be reused for identical bytes. Keep earlier versions and their Git commits. This is append-only behavior in the tool. A Drive owner can still edit or delete files, so retain a separate protected backup for immutable storage.
5. Copy the printed ZIP hash into that profile's `sha256`, review and commit. Repeat separately for audition. Keep the same pin across platforms. Changing any approved path, attribution, license status or file version invalidates the previous ZIP even if the outer hash is re-pinned.
6. For offline preparation mirror exactly the manifest paths beneath a clean directory, with no ledger, .gdignore, generated .import files, raw packs or extra formats. Run `python tools/alpha_release.py prepare --profile alpha --source D:\Approved` without `--upload`. The output is local. For offline use pass `--bundle D:\Vault\arcospace-alpha-assets-v2.zip` and local editor/template archives to every build. Retain the same versioned inventory even offline. Offline checks bind the bytes to the recorded hash, without checking live Drive metadata.

### Reuse existing private overlay ZIPs (recommended)

The prepared source overlays can stay as ZIPs in Drive: no need to re-upload each installed texture, model or audio take separately. For any one profile, add an optional `archives` object to its bundle specification. Each key is a short lowercase alias; record the exact existing filename (also used for offline preparation), Drive version and full archive checksum, not a Drive ID or share link. Put only the actual owner-private file IDs in the protected `ARC_ARCHIVE_IDS` JSON environment secret, keyed by these aliases. Never commit that mapping.

```json
{
  "archives": {
    "planet_overlay": {
      "filename": "Arcospace - private Playswap planet overlay (29 variants).zip",
      "source_version": "3",
      "sha256": "<64 lowercase hex characters>"
    }
  },
  "files": [
    {
      "archive": "planet_overlay",
      "member": "private/planets/playswap/map/terra-colour.jpg",
      "path": "private/planets/playswap/map/terra-colour.jpg",
      "sha256": "<64 lowercase hex characters>",
      "status": "approved",
      "license": "<reviewed license and evidence>",
      "attribution": "<exact required credit>"
    }
  ]
}
```

These example placeholders are not approvals. The member path must exactly match the runtime destination. For a selected profile, the protected mapping might look like `{"planet_overlay":"<PRIVATE_ID>"}`. Keep archive IDs and credentials out of Git and logs; the build consumes the prepared bundle and does not need this mapping.

To generate a private **candidate** inventory from an existing downloaded ZIP, without assuming redistribution rights:

```powershell
python tools/alpha_assets.py "D:\Vault\owner-overlay.zip" --version 3 > D:\Vault\candidate.json
```

Compare its archive hash with Drive metadata, and replace the example version with the real Drive version. If the owner’s local ZIP hash is known but the connector cannot report Drive version, omit `--version`: `source_version` is then explicitly `null`, usable only for local/offline source preparation. Online sourcing fails closed until the actual version is recorded and the changed bundle is reviewed and re-pinned. A checksum is mandatory even offline. The report lists allowlisted runtime paths and individual hashes; every row is unreviewed and has empty license and attribution. Select only required files, set the archive alias on each row, and review the actual license and dependencies before adding entries to the versioned profile manifest. No approval is implied by ownership or a generated inventory.

The online preparation step requires a non-null verified source version and validates owner privacy, the pinned source version and checksum, then downloads each archive once. It rejects unsafe, duplicate/case-conflicting, encrypted, linked, unsupported or oversized entries and bounds expansion; only the explicitly selected, hash-pinned runtime members are read. Safe unselected entries and nonruntime metadata are never copied. An archive source must be used by at least one selected member. Existing individually pinned files remain supported and may be combined with archive sources. Audition-only audio restrictions are unchanged.

For offline preparation put exactly the pinned source archives in a local directory (unlinked files named as in the manifest):

```powershell
python tools/alpha_release.py prepare --profile audition --source-archives D:\Vault
```

For mixed individual and archive sources, pass both `--source D:\Approved` (only individually pinned files) and `--source-archives D:\Vault`. This offline route checks archive and member bytes, not live Drive privacy or versions; retain the approved metadata snapshot. The same canonical output ZIP and version pin are used for all targets. Changing an archive pin or any selected row requires a new bundle review.

### Overlay audit

- Planet paths use `private/planets/playswap/{map,detail}` and the existing colour, emission, clouds, normal, ORM and ring formats. Every selected skin needs its map colour. The loader falls back to public planets when absent.
- PoIs use `private/poi/playswap/catalog.cfg`, the referenced map/dossier glTF files, external buffers and textures. The tool checks the dependency closure. Keep the original .bin alongside its glTF for import. Godot bakes it into the scene. The optional hand-edited `private/poi/catalog.cfg` and arbitrary scripts/scenes are outside this approval format.
- The four developer banks use `user://` before `res://private/{space,ground,ui,starfront}_sfx/YY-NNN.ogg`. Their normal .gdignore installation is unsuitable for export. The clean stage writes a keep importer and explicitly includes only listed takes. The PCK/Android checks compare raw bytes and verify texture/scene remaps and imported payloads. Runtime probes load resources and decode Ogg on Windows and simulator. Use clean device data when checking packaged assets so overrides cannot mask failures.
- The [music player](../scripts/music.gd) retains its logical scene cues but the eight former placeholder MP3s are removed; the default is silence. `soundtrack.status: none` pins the canonical hash of an empty MP3 inventory and forbids surprise tracked MP3s in every build profile. The separate [soundtrack preview](music_preview.md) remains excluded by all tracked presets. Only explicitly owner-authorized, prepared takes under `private/music_preview/` can enter `audition` with `owner-only` status. Use the exact pool IDs and Ogg limits in `scripts/audio/music_preview.gd`. The isolated audition stage lifts that exclusion only for the allowlisted inputs. No preview track is eligible for `alpha`, including the unverified boss track. Keep user storage free of overrides on tester devices. If authored replacement music is added later, review **each** recording and rights, use the canonical `soundtrack_sha256` from the exact inventory, set `status` to `approved`, supply required attribution, and wire the approved cue paths. Any changed soundtrack requires a fresh review. The game retains existing notices and adds `alpha-attribution.txt` to private packs.

## Owner credentials and manual CI

Use a private My Drive folder in the existing Arcospace library. Require owner-only access for it and the listed sources. No permission writes are implemented. Use an owner-authorized desktop OAuth client with Drive API enabled, offline access and a refresh token. Grant read access to selected files and write access to the chosen folder (for example via Drive file access with the owner's explicit Picker selection). Verify the app can list and create files there. Keep the refresh token in a secret manager and revoke it if compromised. See [Drive scopes](https://developers.google.com/workspace/drive/api/guides/api-specific-auth) and [resumable uploads](https://developers.google.com/workspace/drive/api/guides/manage-uploads).

Set `ARC_CLIENT_ID`, `ARC_CLIENT_SECRET`, `ARC_REFRESH_TOKEN` and `ARC_DRIVE_FOLDER` (plus `ARC_ARCHIVE_IDS` when using archive sources) as protected **environment** secrets in `alpha-owner` or inject them only into the local process. Use [environment branch restrictions](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) for main only and require owner review where available. Never put them into repository-wide secrets, PR jobs, shell history or the project. If environment protection is unavailable, keep credentials local. The workflows restrict private dispatch and reruns to the repository owner on main. Leave `public-fallback` empty.

- Before dispatch select the release commit on main, set the three-part version and increment the build integer once for the whole release. Check the bundle pin and signing settings in that commit.
- Run **Closed Alpha Release** once with the desired profile, or use the default Windows launcher. All three jobs check out the pinned event SHA. Windows runs the portable smoke, Android produces the ARM64 APK, and macOS 26 with Xcode 26.6 tests an unsigned simulator app unless `ios_device=true` is selected on the protected alpha profile. Simulator builds are test-only. Signed cloud Apple export requires the owner provisioning below.
- Public runs retain reports, checksums and logs only. Private runs use temporary runners without asset caches or GitHub artifact uploads. Raw child output is suppressed for private runs. Failed stages and child exit codes remain visible. Successful packages, checksums and reports go to owner Drive with a hash suffix. Local private runs remain local unless `--upload` is set.
- Compare the **full commit, contract SHA-256, version, build, Godot, template hash, profile and bundle SHA-256** across reports. Reject partial runs or mismatches. Pin inputs and retain output hashes. Platform code signing, timestamps, import products and packaging can vary between builds. Only the prepared asset ZIP promises byte-for-byte reproduction.

## Platform sign-off

### Windows

```powershell
python tools/alpha_release.py build --profile alpha
```

Check the output hash with Get-FileHash. Launch the unzipped copy on a separate machine and check graphics, audio and Continue. The portable EXE is unsigned. Keep the existing project and contributor notices with it.

### Android

Use JDK 17, Android platform 36, platform-tools and build-tools 36.1.0. Set absolute `JAVA_HOME` and `ANDROID_HOME`. Use the owner's **existing** update key. Set `ARC_KEYSTORE` to single-line base64 of the keystore, `ARC_ALIAS` to its alias and `ARC_PASSWORD` to its shared store/key password in the owner environment. Godot uses one password. Never commit keystore bytes. Verify the last trusted APK with `apksigner verify --print-certs old.apk` and commit the lowercase certificate SHA-256 without colons in `android_certificate_sha256`. Keep `com.example.arcospace`. A previous debug build signed with a different key cannot update in place. No key is created or replaced.

```powershell
python tools/alpha_release.py build --profile alpha --target android
python tools/alpha_release.py build --profile alpha --target android --serial DEVICE_SERIAL
python tools/alpha_release.py build --profile alpha --target aab
```

Only `--serial` requests an adb installation. It uses install -r, restarts the activity and checks that it remains resumed. The optional AAB route requires Gradle dependency access and `ARC_BUNDLETOOL` pointing to the [pinned 1.18.3 jar](https://github.com/google/bundletool/releases/tag/1.18.3). It validates the bundle manifest and JAR signature. No store upload occurs.

1. Clean install on a dedicated ARM64 device or fresh profile. Verify the certificate and code, install the signed APK, reach the menu, start normal Starfront, inspect one approved planet and PoI, save, force-stop and Continue. Check an audition bank separately on the owner's test profile only.
2. On another test profile start with the previous trusted APK. Record ship, sector, Hull, deck and progress. Keep a recoverable device backup or a disposable test save. Update with `adb -s SERIAL install -r new.apk`. Confirm Continue, play one turn, save and relaunch. Check for crashes, load errors and unexpected fallback assets.
3. On failure retain the installed app and its data. Record the version, signing digest and error. Investigate signature and downgrade errors first. Never uninstall or clear data to force an update. Restore the backed-up profile to a separate device if needed. Retest a forward fix with the same key and a higher build number.

### iOS

Use an Apple Silicon Mac with Xcode 26.6 selected, first-run setup complete and an available shutdown iPhone simulator with its iOS runtime installed. See [Godot's iOS export guide](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_ios.html). No Apple account is used for the simulator.

```sh
python3 tools/alpha_release.py build --target simulator
python3 tools/alpha_release.py build --profile alpha --target simulator
python3 tools/alpha_release.py build --profile alpha --target device
```

The simulator step switches only its staged project to Compatibility. Xcode builds an unsigned app. The job clones a shutdown iPhone, erases only the clone, installs, launches and waits for a new marker from the ready expedition scene after the real menu Start action. The clone is deleted afterward. The simulator-only autoload preloads the expedition scene before menu prefetch and requires the loading cover to clear. This checks the transition with warm resources. Test cold loading separately on hardware. The autoload and dummy team value are absent from device builds.

### Signed iOS from the Windows PC via GitHub

An actual IPA requires an Apple Developer membership, a registered App ID matching the reviewed `ios_id`, an existing Apple Distribution certificate with its private key, and a valid App Store distribution provisioning profile. These are owner-provided inputs: the launcher never purchases membership, creates/replaces a signing key, requests automatic provisioning, or publishes. Set the following four secret **names** in the existing protected `alpha-owner` environment after the owner has provisioned them:

- `ARC_APPLE_CERT_P12`: single-line base64 of the existing exported distribution certificate and private key.
- `ARC_APPLE_CERT_PASSWORD`: password for that exported PKCS#12.
- `ARC_APPLE_PROVISION_PROFILE`: single-line base64 of the existing App Store distribution provisioning profile.
- `ARC_APPLE_TEAM`: ten-character Apple team identifier.

Do not put values in Git, command history, output reports, ordinary repository-wide secrets, or chat. The environment must restrict branches to reviewed main and trusted owner access. The default launcher lists only secret names: all four present requests `ios_device=true`; none present requests the test-only simulator; partial configuration stops without dispatch. An explicit manually selected signed workflow also fails closed if any secret, app ID, profile, team or certificate is incorrect.

The protected Mac job uses a temporary keychain, installs the existing profile only in the ephemeral runner, verifies the team, exact non-wildcard app identifier, expiry, distribution entitlements and imported certificate, then delegates to the existing signed IPA path. It verifies the exported IPA's actual certificate, embedded profile, team, app identity and package inventory before owner-private Drive delivery. Cleanup removes the imported keychain and installed profile and restores the previous keychain search list. No TestFlight upload or tester invitation is performed. This route needs an actual provisioned Mac GitHub run before claiming signed iOS verification; simulator and synthetic signing tests are not physical iPhone evidence.

For a signed device archive use the provisioned owner Mac. Set the registered App ID in `ios_id` **before** freezing the release commit. Provide the existing Apple Distribution certificate with private key in the login keychain and a matching App Store Connect provisioning profile in Xcode. Set `ARC_APPLE_TEAM` and `ARC_APPLE_PROFILE` to the team ID and installed profile name. The command creates a local signed IPA for later TestFlight review. It does not purchase membership, request automatic provisioning or upload. A TestFlight upload and tester distribution each require separate owner authorization. Test Mobile rendering, touch, GPU frame time, memory pressure, suspend/resume and thermals on physical iPhones.

## Checks and troubleshooting

```powershell
python -m unittest discover -s tools -p "test_*.py" -v
python tools/check_alpha_pack.py
```

The second command accepts the same local `--editor` and `--templates` archives. It uses public stand-ins to test the exact overlay paths, pack structure, Godot resource loading and raw audio decoding. It does not certify private licenses or device performance. For a failed release use the first failing step in the report and log. A missing credential, changed source, invalid hash or failed import blocks delivery. Restore the exact input or review a new version. Never bypass validation to ship.
