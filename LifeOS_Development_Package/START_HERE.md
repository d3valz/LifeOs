# Start here — LifeOS
Prepared 21 December 2026 • Android-first specification, not an implemented app.

## Install safely in your existing project
1. Download the ZIP. Open/extract it into `C:\Users\Personal\Projects\life_os` using Windows Explorer. The ZIP contains exactly one top-level folder, `LifeOS_Development_Package`. If that folder already exists, extract elsewhere and compare before merging; do not overwrite it.
2. Open the existing `life_os` project root in VS Code (the folder with pubspec.yaml).
3. If the root has no AGENTS.md, copy the package's AGENTS.md to the project root. If one already exists, ask Codex to reconcile the two, never blindly overwrite. The package copy remains the canonical handoff.
4. Open Codex in VS Code and paste the entire INITIAL_CODEX_PROMPT.md (excluding its heading if desired).
5. Let Codex inspect and implement Phase 1. Review its plan and run tests before moving to the next phase.

No lib/, android/, pubspec.yaml, test/, or other generated Flutter source files are included in this ZIP. It makes no changes to your computer by itself.

## Your verified baseline
- Windows 10 Pro, VS Code with Flutter and Codex extensions, Flutter stable 3.50.3 / Dart 3.14.3 (as reported).
- Android SDK: C:\Users\Personal\Downloads\AndroidSDK; Android Studio bundled JDK at C:\Program Files\Android\Android Studio\jbr; required NDK 28.2.13676358 installed.
- The default Flutter sample built, installed and ran on HONOR X7c (ALT LX2, Android 14 API 34, arm64) using wireless ADB. Physical connection can change after sleep.
- Visual Studio desktop warning is irrelevant for Android. Do not reinstall tooling, change SDK versions or recreate the app unless a real blocker requires it.
- LifeOS features are specifications only; no feature code is included or tested.

## Testing locally
From the project root (CMD/PowerShell):
```
flutter doctor -v
flutter devices
flutter pub get
flutter analyze
flutter test
flutter run -d <device-id-from-flutter-devices>
```
Replace the placeholder with the *current* device ID, e.g. the live wireless address. If disconnected, use current IP:port in Wireless debugging (not pairing port). Do not run multiple Gradle builds concurrently. If needed, in CMD set JAVA_HOME to the Android Studio jbr path, then inside android run gradlew.bat --stop. Do not delete caches or force-kill arbitrary Java processes.

For a locally installed test APK: `flutter build apk --debug`. Release packaging comes last; never share signing secrets or commit them.

## Reading order
AGENTS.md → MASTER_SPEC.md → DECISIONS.md → DESIGN_SYSTEM.md → ARCHITECTURE.md → modules/ → ROADMAP.md → ACCEPTANCE_TESTS.md → ui_references/README.md. INITIAL_CODEX_PROMPT.md is the copy/paste handoff.
