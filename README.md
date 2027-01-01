# VIRA · Study tracker

VIRA is an offline-first Flutter app for tracking lectures, coursework and coding practice across Android and Windows. It stores progress locally with Drift and SQLite. Google Drive sync is optional.

![The VIRA study dashboard showing four sample courses and lecture progress](docs/study.png)

*The screenshot uses sample data. A new installation starts with an empty library.*

## What you can build

- Import paginated YouTube playlists, track completion dates and refresh courses without losing notes or ticks.
- Turn book contents and college documents into editable lists. Review uncertain entries before saving.
- Plan GATE CS study, log DSA problems and track assignments, marks and exam countdowns.
- Search across the library and review progress with weekly charts and GitHub and LeetCode calendars.
- Export and restore JSON backups. Manual Drive sync tracks revisions and asks how to resolve conflicting edits.

## Start locally

Use Flutter stable with Dart 3.12 or later. The test environment used Flutter 3.50.4 and Dart 3.14.4. Run commands from the repository root. No Google account or API key is needed for the local tracker.

~~~sh
flutter pub get
dart analyze lib test
flutter test
~~~

To try the app without any service setup, add a problem under **DSA**, mark it solved and open **Progress**. The automated tests use sample records and simulated services.

### Android

With an Android SDK and a connected device or emulator, run:

~~~sh
flutter run
~~~

For a signed APK, supply your own keystore and signing details as environment variables in your local build environment. Keep them out of Git.

| Variable | Purpose |
| --- | --- |
| VIRA_APPLICATION_ID | Your Android package name. Defaults to org.example.virastudy |
| VIRA_KEYSTORE | Absolute path to your keystore |
| VIRA_KEY_ALIAS | Signing key alias |
| VIRA_STORE_PASSWORD | Keystore password |
| VIRA_KEY_PASSWORD | Key password, if different |

Run `flutter build apk --release`. Without a keystore the release is unsigned. Keep the same package name and signing key for updates.

### Web

Place [drift_worker.js](https://github.com/simolus3/drift/releases/download/drift-2.36.0/drift_worker.js) and [sqlite3.wasm](https://github.com/simolus3/drift/releases/download/drift-2.36.0/sqlite3.wasm) from the matching Drift 2.36.0 release in the **web/** folder. These generated dependencies are excluded from Git. Use Node.js 22 or newer for the cache script.

~~~sh
flutter build web --release --no-web-resources-cdn
node tool/offline.mjs
~~~

Serve **build/web/** over localhost or HTTPS with the WebAssembly MIME type **application/wasm**. For example, with Python installed, run `python -m http.server 8080 --bind 127.0.0.1 --directory build/web` and open http://127.0.0.1:8080. Let the first load finish before testing offline. Keep the same browser profile, hostname and port to reopen the same local library.

### Windows desktop launcher

Build the web app first. On Windows with Chrome and the .NET Framework C# compiler, run the following in PowerShell.

~~~powershell
.\desktop\Build.ps1
.\build\windows\VIRA.exe
~~~

The launcher embeds the web build and serves it on http://127.0.0.1:2037 in Chrome's Default profile. Create a desktop shortcut to the executable if desired. The launcher uses the system tray and serves only the local machine.

## Optional integrations

- **YouTube and Gemini** — Enable the relevant APIs in your own Google project and enter your keys in Settings. Use the paste-and-review workflow to import extracted text without a Gemini key.
- **Coding profiles** — Append `--dart-define=GITHUB_USERNAME=YOUR_HANDLE` and `--dart-define=LEETCODE_USERNAME=YOUR_HANDLE` to the Flutter build or run command. These public names are embedded in the build. Leave them unset for manual tracking. Live calendars require Android or the Windows launcher. Provider responses can change.
- **Google Drive** — Enable the Drive API and create a Web OAuth client. Register the exact JavaScript origin you use. For Android, create an Android client in the same project using your package name and signing certificate SHA-1. Enter the Web client ID under **Sync & backup** on both devices. Use the same account and select **Sync now**. VIRA requests only the Drive app data scope.
- **Windows sign-in** — Before using Drive in the desktop launcher, run `.\desktop\Configure-Google.ps1 -ClientFile "C:\path\outside-the-repo\client.json"` with your Web OAuth client file. The script protects the local configuration with Windows user encryption. Ordinary web hosting uses session-only authorization. Never bundle the client secret into Flutter or a public web build.

Keep exports private. They contain readable study records and notes. Export before changing profiles, reinstalling or clearing browser data. The workout grid targets 2027. Projects is a placeholder.

## Source layout

| Folder | Contents |
| --- | --- |
| lib/ | Flutter UI, local storage, importers and revision-based sync |
| test/ | Unit and widget tests for storage, conflicts, import, restore and responsive layouts |
| desktop/ | Windows launcher and local configuration scripts |
| tool/ | Offline cache generator |

## License

VIRA source is available under the [MIT License](LICENSE). Manrope is distributed under the [SIL Open Font License](assets/OFL.txt). Third-party packages and platform tools retain their own licenses.
