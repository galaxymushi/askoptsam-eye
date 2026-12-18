# AskOptSam — Play Store release notes

What the code already does, and what still has to happen in the Play Console.

## Build

```powershell
powershell -ExecutionPolicy Bypass -File tool/build_play.ps1        # AAB for Play
powershell -ExecutionPolicy Bypass -File tool/build_play.ps1 -Apk   # APK for a direct download
```

The Play build passes `UPDATE_CHANNEL=play`, which disables the in-app GitHub
self-updater (`UpdateService`). Play requires updates to come from Play; the
self-updater is still enabled in direct-APK builds.

R8 shrinking + resource shrinking are on (`android/app/build.gradle.kts`), and
Dart is obfuscated with `--obfuscate`. Keep `build/symbols/play` and upload it
with the release so crash reports stay readable.

Release signing needs `android/key.properties` + the keystore. Without it
Gradle signs with the debug key, which Play rejects.

```powershell
# once: create the upload key (keep the .jks and the passwords safe)
keytool -genkeypair -v -keystore android/upload-keystore.jks `
  -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias upload
Copy-Item android/key.properties.example android/key.properties
# then edit android/key.properties with the passwords you just chose
```

`key.properties` and `*.jks` are git-ignored. Enable Play App Signing in the
Console so Google holds the app-signing key and this is only the upload key.

CI (`.github/workflows/android.yml`) runs format check, `flutter analyze`
(zero issues) and the full test suite on every push/PR, then builds an
obfuscated APK and an obfuscated Play AAB. CI has no keystore, so its AAB is
debug-signed: it proves the build compiles, it is not an upload.

## AI keys and the shared brain

No Gemini key is compiled into the app. Chat and hands-free voice both talk to
the brain that already powers the AskOptSam website
(`AppConfig.aiBaseUrl` + `lib/services/hosted_brain.dart` → `POST /api/chat`).
The key stays in the website's server environment, where it can be rotated,
rate-limited and revoked without shipping a new build.

- Chat (`AiService`) streams from `/api/chat` unless the phone has its own key.
- Hands-free voice (`VoiceConciergeService.generateVoiceReply`) uses a direct
  Gemini call only if the user saved their own key, then falls back to the same
  endpoint. The voice rules ride along in the prompt and the endpoint honours
  the `[ACTION:...]` navigation tags, so blind-mode navigation keeps working
  with no key at all.
- No key can be injected at build time: `GEMINI_API_KEY` / `--dart-define` was
  removed from the app entirely. The only key source is one the user pastes in
  Settings (kept in the device keystore, never in the APK).
- `test/play_readiness_test.dart` fails if a base64 key, `builtInApiKey`,
  `buildTimeApiKey` or `GEMINI_API_KEY` reappears anywhere under `lib/`.

Camera AI (aEye describe / read / ask-about-image) works without any key:
`GeminiService` falls back to `HostedVision` → `POST {AI_BASE_URL}/api/image`
on the AskOptSam website, which keeps the Gemini key server-side. The app
posts the raw JPEG with `X-Question` (percent-encoded) and `X-Lang`, and gets
`200 {"ok": true, "text": "..."}` back.

Live backend (since Dec 2026): `https://askoptsam-eye-api.vercel.app` — the
website deployed from the personal Vercel account because the old team project
(`galaxymushizo-5199s-projects`) was blocked for fair-use. `/api/chat`,
`/api/image`, `/api/status` are live; `/api/chat` and `/api/image` both send
CORS headers and answer `OPTIONS` preflights so the Flutter web build can call
them too. `AI_BASE_URL` (default in `lib/config.dart`) can point at another
deployment without changing the app logic.

The hosted endpoints are rate-limited per anonymous client (12/min, 120/day by
default). Postgres (`DATABASE_URL`) is not set on the new project yet, so the
rate-limit buckets currently live in server memory (per instance) and
`/api/health` returns 500; add `DATABASE_URL` when moving to full traffic.

## Data at rest

Chat history and AI memory are encrypted with AES-256-GCM
(`lib/services/local_cipher.dart`, `package:cryptography`). The 256-bit key is
generated on first run and kept in the platform keystore through
`flutter_secure_storage`; it never leaves the device. Values are stored as
`v1:<base64(nonce|ciphertext|mac)>`.

- Chat JSON on disk (`LocalChatStore`) and the AI memory blob
  (`ai_memory_v2_<uid>`) are both encrypted.
- Data written by older builds (plain JSON, plain string list) still loads and
  is re-written encrypted on the next save.
- A tampered or unreadable blob is treated as empty instead of crashing the app.
- On platforms without a keystore (web), data falls back to plain storage so a
  user never loses their own history.
- Health data is excluded from Google cloud backup and device transfer
  (`android:allowBackup="false"` + `res/xml/data_extraction_rules.xml`).

## Play Console declarations

- **Permissions**: the app declares INTERNET, CAMERA, RECORD_AUDIO, WAKE_LOCK,
  VIBRATE, FOREGROUND_SERVICE, FOREGROUND_SERVICE_SPECIAL_USE and
  POST_NOTIFICATIONS. `SYSTEM_ALERT_WINDOW`,
  `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` and `USE_FULL_SCREEN_INTENT` were
  removed because the app does not draw over other apps or need them.
  `test/play_readiness_test.dart` guards this.
  - `FOREGROUND_SERVICE_SPECIAL_USE` needs a written justification in the Play
    Console: hands-free voice wake for blind and low-vision users.
- **Account deletion**: Settings → Delete account wipes chats, AI memory,
  notifications and the account itself. Play also asks for a web link where
  users can request deletion by email (optsamtz@gmail.com).
- **Data safety**: chat text, name and email are collected; chat history and AI
  memory stay encrypted on the device.
- **Health apps**: declare the app under Health & Fitness / Medical and keep
  the in-app disclaimer (“AskOptSam can make mistakes…”) visible.
- **AI-generated content**: the app discloses that answers come from an AI and
  offers feedback buttons on every reply.
- **Privacy policy URL** must be public web hosting, not only the in-app screen.
- **Content rating** questionnaire and **target API level**: Flutter 3.47
  targets API 36, above Play's current minimum.

## Still to do outside the code

- Create `android/key.properties` + the upload keystore and enable Play App
  Signing. Without this there is no uploadable bundle.
- Publish the privacy policy at a public URL and the account-deletion web page.
- Write the `FOREGROUND_SERVICE_SPECIAL_USE` justification in the Console.
- Exercise the hosted AI endpoints (`/api/chat`, `/api/image`) with real
  traffic; add `DATABASE_URL` on the new Vercel project so rate-limit buckets
  are shared across instances, and rotate the Gemini key that was shared in
  chat.
