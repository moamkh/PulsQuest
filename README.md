# Pulse Quest

Pulse Quest is an Android-first, local-only fitness and personal health-record tracker built with Flutter Material 3. It combines a playful arcade home with practical General, Body, and Food workflows. Manual entry works offline; AI is optional and off until an HTTPS provider and token are configured.

## Requirements and setup

- Flutter 3.38.7 / Dart 3.10.7
- Android SDK 35 and the Flutter-preferred Android NDK (`28.2.13676358`)
- JDK 17 for Android builds
- Android 7.0 (API 24) or newer on the device

From PowerShell, set environment variables for the current process only (adjust paths to your machine):

```powershell
$env:PATH = "C:\path\to\flutter\bin;$env:PATH"
$env:ANDROID_HOME = "C:\path\to\Android\Sdk"
$env:JAVA_HOME = "C:\path\to\jdk-17"
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

No global Flutter, Gradle, Android-license, or provider configuration is required by the source. Downloaded tools belong under the ignored `.tools/` directory. Flutter's Android Gradle plugin requires the preferred NDK to strip native debug symbols; install it through your normal authorized Android SDK process before building. The ignored `android/local.properties` can point to a project-local SDK without changing the original SDK installation.

## Using the app

- **Home:** real completed entries award 25 XP each. Levels and streaks derive from saved activity dates; there are no health-outcome rewards or seeded records.
- **General:** select week/month/year dates; add blood, stool, urine, ultrasound, other tests, doctor visits, notes, and symptoms. Structured results retain analyte, value, units, the report reference range, flag, and review state. Trends separate normalized analytes and units. Unresolved symptoms support check-ins, snoozing, follow-up guidance, and resolution.
- **Body:** log gym workouts with per-exercise todos, or walking/swimming/cycling with duration. Paste a coach plan for consented AI parsing, or use the editable offline three-gym/three-cardio template. Preview changes before scheduling up to 104 weeks; plan keys prevent duplicates and midweek starts never create earlier entries.
- **3D and avatar:** drag to rotate, pinch to zoom/pan, tap mesh regions, and switch exterior/organs/muscles/skeleton. Region explanations link only to actual symptoms, reviewed flags, and pain records. Measurements and AI estimates are separate. Five encrypted progress-photo viewpoints are supported.
- **Avatar view:** open **Body → 3D & avatar → 3D atlas → Avatar**. Choose **Measurements only** (the default), **Female**, or **Male**, select a saved measurement snapshot, and use **Full screen avatar** for the same controls with a live profile title. Bundled PQA meshes and bounded measurement/profile fitting work offline without AI or research files. Unmeasured zones are estimated; optional private research weights are neither bundled nor required, and the app falls back safely when they are absent. Photo fitting remains a proposal, not a shipped feature.

Current emulator captures: **Female** ([front](docs/emulator/avatar-v3/female-front.png), [back](docs/emulator/avatar-v3/female-back.png), [left](docs/emulator/avatar-v3/female-left.png), [right](docs/emulator/avatar-v3/female-right.png)); **Male** ([front](docs/emulator/avatar-v3/male-front.png), [back](docs/emulator/avatar-v3/male-back.png), [left](docs/emulator/avatar-v3/male-left.png), [right](docs/emulator/avatar-v3/male-right.png)).

- **Food:** set targets independently for each day, plan or log meals at any time, edit servings/macros, and check meals eaten. Planned meals do not count until consumed.
- **Deletion:** deleting an entry also deletes its imported encrypted photos. Progress-photo deletion requires confirmation.

## Optional AI and privacy

Open **Settings → AI & privacy**. The CupAI preset (`https://api.cupai.ir/v1`) is tentative: verify the endpoint, model, and privacy terms before entering a token. A custom OpenAI-compatible HTTPS base URL is also supported; the default editable model is `gpt-6-luna`.

- Tokens are masked in the UI and stored separately per endpoint using `flutter_secure_storage`. They are never written to the event JSON.
- **List models** calls `GET /models`; **Send real test** makes a real chat completion request.
- Chat and vision use `POST /chat/completions`. Optional web search uses `POST /responses` with the `web_search` tool and displays returned annotations. Unsupported 400/404 responses are reported; the app does not pretend search occurred.
- Every AI action first shows the destination and exact data categories. Nothing is sent automatically.
- Summary payloads remove event IDs, photo names, local paths, plan keys, and unrelated metadata. Photos are sent only for the specific confirmed vision action.
- HTTPS is required, redirects are refused, cleartext is disabled, and requests have timeouts. There is no analytics, account, cloud database, or hardcoded credential.

Local events, settings, and imported photos are AES-GCM encrypted. The JSON encryption key is protected by Android secure storage/Keystore. Android backup and device-transfer extraction are disabled. A failed startup load blocks writes until retry succeeds; failed saves roll back and the write queue remains usable.

## Checks and previews

```powershell
dart format lib test
flutter analyze
flutter test
flutter test --dart-define=PULSE_QUEST_PRIVATE_TESTS=false
flutter test test/preview_test.dart --dart-define=PULSE_QUEST_PREVIEWS=true
```

Private model/research tests skip automatically when their ignored `.tools/bodylab` inputs are absent; the second command also simulates that clean-clone condition without moving local files. Missing/corrupt-model fallback coverage remains active. The app and bundled-asset tests do not require research inputs.

The preview test is opt-in and skipped by the ordinary test command. It loads the Flutter SDK's real Roboto and MaterialIcons fonts once, checks rendering at 360×800, and writes PNGs for Home, General, Body, Food, 3D exterior, organs, and skeleton to `docs/screenshots/`. Sample records exist only in test memory and are never installed as user data.

For reproducible local Android builds, `android/gradle.properties` limits Gradle to 2 GB heap, two workers, and no daemon or parallel execution. The verified Adoptium JDK17 ZIP and extracted runtime are ignored under `.tools/`; the ZIP's SHA-256 was checked against the official Adoptium API metadata.

If `download.flutter.io` is unavailable, `.tools/package_flutter_engine.ps1` packages the exact official Flutter engine JARs already installed with the SDK into local debug AARs. The ignored `.tools/flutter-maven` repository in `android/build.gradle.kts` supplies those artifacts without a mirror and is scoped to `io.flutter`; remove that local repository when using the normal Flutter artifact host. Its POM contains the exact embedding dependencies declared by Flutter 3.38.7 `engine/src/flutter/tools/androidx/files.json`, including ReLinker and excluding Play Core for this non-deferred app.

## Verified debug APK

- Artifact: `build/PulseQuest-debug.apk` (also `build/app/outputs/flutter-apk/app-debug.apk`)
- Size: **136,829,150 bytes**
- SHA-256: `14c3e3a548fab56282200d83379baf4eb40cfbb384e3ac296bd956800a9493f3`
- Application ID / label: `com.example.gymtracker` / `Pulse Quest`
- SDK levels: minSdk 24, targetSdk 36, compileSdk 36; native code for arm64-v8a, armeabi-v7a, and x86_64
- `apksigner verify --verbose --print-certs`: one signer, **Android Debug**, APK Signature Scheme v2 verified
- Gradle `assembleDebug`: 168 tasks, successful with the project-local SDK/NDK and JDK17
- DEX class-definition inspection confirms ReLinker, FlutterLoader, Lifecycle, FragmentActivity, MainActivity, FlutterActivity, and plugin classes. `WindowInfoTrackerCallbackAdapter` is present. Flutter's `files.json` names the pre-stable `WindowInfoRepositoryCallbackAdapter`; stable AndroidX window-java renamed it, so that legacy name is intentionally not injected.
- A fresh project-local Android 29 x86_64 emulator booted, installed this APK, and cold-launched `com.example.gymtracker/.MainActivity` successfully (`Status: ok`, displayed in 3.04 s), with no `FATAL EXCEPTION`. The emulator was stopped afterward. Its SwiftShader driver emitted Impeller uniform-limit warnings, a software-renderer limitation rather than a startup failure.

This is a debug package only; it has not been installed on a physical device or submitted anywhere.

## Anatomy renderer debug APK

- Artifact: `build/PulseQuest-anatomy-debug.apk`
- Size: **157,637,073 bytes**
- SHA-256: `57896ce3739f4f97f3293b6b3e49943a2d249deb0982205c457b8aa9a5bdc96c`
- Debug v2 signature verified with `apksigner`.
- Static checks: `flutter analyze --no-pub` clean; 22 tests pass, including atlas/index coherence and mocked `pulse/atlas` open/frame/pick/close wiring.
- The Android backend uses Flutter `SurfaceTexture` textures, a dedicated GL thread, lazy first-frame EGL creation at real dimensions, streamed 64 KB mesh uploads, and a non-presented color-ID pick pass.

Original, uncropped emulator captures from the dedicated Android 29 x86_64 AVD:

- [Muscles — front](docs/emulator/atlas-muscles-front.png)
- [Muscles — torso focus](docs/emulator/atlas-muscle-torso.png)
- [Skeleton](docs/emulator/atlas-skeleton.png)
- [Organs](docs/emulator/atlas-organs.png)
- [Tapped trachea — highlighted with detail](docs/emulator/atlas-structure-detail.png)

The emulator was stopped after capture. No physical device was used.

## Limitations

- This is record-keeping and fitness software, not a diagnostic tool. Confirm abnormal findings and persistent symptoms with a qualified clinician; urgent symptoms need urgent care.
- Provider capabilities and response formats vary. AI can be wrong or decline a request. Vision-derived fat/muscle ranges are rough, editable estimates with uncertainty; bone density is never AI-estimated.
- The 3D model is a procedural educational mesh, not a medical imaging or diagnostic model. Avatar proportions are visualizations of user measurements, not body-composition analysis.
- There is currently no backup/export/migration flow. Losing the device or secure key can make local records unrecoverable; deletion is irreversible.
- Photo import currently uses the device gallery. No emulator or physical-device behavior is implied by widget tests.
- Debug APKs use Flutter's normal debug signing only. Release signing, store deployment, and production release configuration are intentionally not included.
