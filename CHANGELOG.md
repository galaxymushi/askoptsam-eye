# Changelog

All notable changes to **AskOptSam** are documented in this file.

## [2.4.25] - 2026-12-08

### Fixed
- **Mascot**: restored the original cloud-like character that follows the pointer and blinks; the Onee cone experiment is removed.
- **Microphone**: the wake-word listener turns itself off after 30 seconds without a wake word instead of restarting forever.
- **Speech after image recognition** starts sooner: the first sentence is synthesized while the description is still streaming.
- 74 tests passing; `flutter analyze` shows no new issues.

## [2.4.24] - 2026-12-08

### Added
- **Maktaba Mpya**: 30 new eye-health facts (Kiswahili and English) with real, freely licensed photographs and full attribution. The Maktaba now switches through them one by one every 10 seconds, and stops switching when the system asks for reduced motion.
- **New Mascot (Onee)**: the mascot is now a blue cone with one big eye, exported from Bible Strong Avatar Lab (`assets/avatar/onee.avatar.json`). It floats, blinks, looks around, hops on tap and shows a thinking state. `mascot_test.dart` covers size, painting and tap.

### Changed
- **One theme**: the Eye screens now use the app's blue (`#0A5FF2`) and Inter, instead of a second blue (`#0B3C91`) and Poppins.
- **One app bar**: every inner screen uses `AskAppBar`; the Eye screens keep their labelled, large-touch back pill.
- The medical disclaimer and photo credits are now body-sized and full-ink (WCAG AA), instead of 12.5px / 11.5px grey.
- The stop-speaking bar separates from the content and grows with large text instead of clipping it.
- README download links point at v2.4.23 instead of the outdated v2.4.7.

## [2.4.23] - 2026-11-30

### Changed
- **Donation tile** in Settings: replaced the heart icon with a clean email icon and made tapping it open the email client directly (mailto:optsamtz@gmail.com) so users can reach out with one tap.
- **Voice startup speed**: TTS prefetch now triggers earlier (lowered thresholds in chat and aEye streaming) so speech begins sooner after text starts appearing.
- Maktaba refresh from v2.4.22 retained.

## [2.4.22] - 2026-11-30

### Changed
- **Maktaba (Library) content refreshed to current 2025-2026 evidence**:
  - **Blue light fact** corrected: no scientific evidence that screen blue light damages eyes (AAO, Cochrane 2020 review); blue-light blocking glasses do not reduce digital eye strain. The real issues are night brightness, close proximity and reduced blinking. Removed the recommendation to buy blue-filter lenses.
  - **Childhood myopia fact** expanded with modern control treatments now standard of care (IMI 2025 / WSPOS 2025): low-dose atropine 0.01–0.05%, orthokeratology, MiSight dual-focus lenses — plus the global projection that nearly half the world will be myopic by 2050.
  - **Glaucoma fact** now lists SLT laser therapy as current first-line treatment for open-angle glaucoma (LiGHT trial / NICE guidance).
  - 59 tests still passing; `flutter analyze` clean.

## [2.4.21] - 2026-11-30

### Added
- **`EyeVoiceCommandBar` (new `lib/eye/widgets/eye_voice_bar.dart`)**:
  - A large, accessible on-screen voice-command button inside every aEye camera
    screen so blind and low-vision users can drive the camera hands-free.
  - `parseEyeVoiceCommand` classifies Kiswahili and English speech into 16
    intents: torch on/off/toggle, auto-describe on/off/toggle, faster/slower,
    repeat, go home, find object, read, ask, describe, and visual question —
    with whole-word matching so `rudia` (repeat) never collides with `rudi`
    (go back).
- **`ConciergeNavigator` action routing**: the voice concierge can now open
  `aEye` navigate / read / ask, Settings, Library, and Chat directly from a
  spoken command, with `app_shell.dart` wiring each action to the right tab and
  `EyeCameraAction`.
- **`[ACTION:...]` reply tags**: `extractActionFromReply` parses a single
  trailing action tag emitted by the LLM (e.g. `[ACTION:FIND:mlango]`) and
  strips it from the spoken reply, so voice mode can speak the answer and then
  act on it.
- **Support / Donation tile** in Settings (bilingual EN/SW) that copies
  `optsamtz@gmail.com` to the clipboard.

### Fixed
- **Passive wake-word listening** is now allowed on every tab
  (`setPassiveWakeAllowed(true)`) instead of only the chat tab, so saying
  "Eye" / "aEye" / "AskOptSam" wakes the assistant from anywhere in the app.
- **Voice test coverage**: `test/voice_concierge_test.dart` grew to cover wake
  phrases, wake-prefix stripping, command classification, navigator routing,
  low-light detection, `[ACTION:]` parsing, and hands-free Eye voice commands
  (59 tests passing).

## [2.4.7] - 2026-11-08

### Added
- **Cloud Firestore Chat History Synchronization (`FirestoreChatStore` + `LocalChatStore` Hybrid)**:
  - Provisioned **Cloud Firestore** in project `askoptsam-eye` with strict owner-scoped security rules (`firestore.rules`) so each user's saved optometry conversations (`users/{uid}/sessions/{sessionId}`) and profile (`users/{uid}`) sync automatically across devices while remaining accessible offline.
- **Comprehensive Legal & Data-Protection Policy (`LegalText` — Tanzania PDPA 2022 & International Standards)**:
  - Expanded bilingual (Kiswahili & English) **Privacy Policy & Terms of Service** (`Sera na Masharti`) with 10 privacy sections and 9 legal terms sections: strict data minimization, zero retention of Eye camera images/voice audio, strict no-sale/no-ad-tracking guarantee, right to instant erasure (`Delete all chats`), clinical non-diagnosis disclaimer, low-vision mobility safety disclaimer, limitation of liability, indemnification, and governing law of Tanzania.

---

## [2.4.6] - 2026-11-08

### Fixed
- **Ultra-Low-Latency Streaming Neural Voice (`GeminiVoice`)**:
  - Upgraded primary TTS model to `gemini-3.8-flash-tts` (`~2.8–3.2s` synthesis vs `5–15s` previously) with automatic fallback to `gemini-2.5-flash-preview-tts`.
  - Added sentence-level parallel prefetch (`GeminiVoice.splitSentences`): synthesizes and plays the **first sentence immediately** while remaining sentences download concurrently in the background, cutting initial wait time by 70%.
- **Eliminated Mid-Sentence Speech Cutoffs**:
  - Added strict `_activeRunId` cancellation token and isolated per-run `.wav` files (`eye_voice_${runId}_0.wav` / `eye_voice_${runId}_rest.wav`) so background navigation announcements (`homeSpeak`) can never interrupt or overwrite active `Soma` / `Elezea` / `Uliza` speech.
  - Concatenates all multi-part `inlineData` PCM audio buffers (`ttsExtractAllPcm`) and plays remaining sentences seamlessly to completion with `AudioContextAndroid(stayAwake: true)`.
  - Stopped active home speech immediately upon opening `ReadScreen`, `DescribeScreen`, `AskScreen`, or `SettingsScreen`, and prevented `DescribeScreen`'s auto-describe timer from interrupting ongoing speech.

### Added
- **Firebase Cloud Authentication (`askoptsam-eye`)**:
  - Connected live **Firebase Authentication** (Email/Password) under project `askoptsam-eye` for cloud user accounts, usernames (`displayName`), and email password resets, while keeping chat history fast and lightweight on the phone (`LocalChatStore`) with automatic offline account caching.
  - Added show/hide password eye toggle on all password fields (`SignInScreen`, `SignUpScreen`, `ForgotPasswordScreen`, `ProfileScreen`).
  - Added password change (`changePassword`) in `ProfileScreen`.

---

## [2.4.5] - 2026-11-08

### Fixed
- **Android IPv6 Blackhole Fix (`GeminiHttp`)**: Fixed `dart:io` hanging for 20+ seconds on mobile/ISP networks with broken IPv6 (`AAAA`) routes to `generativelanguage.googleapis.com` by resolving IPv4 (`A`) addresses first (`<40ms` TLS connect).
- **Gemini Neural Voice Playback (`GeminiVoice`)**: Writes synthesized 24 kHz WAV clips to temporary storage and plays via `DeviceFileSource` on Android so `Charon`, `Kore`, `Puck`, `Aoede`, `Fenrir`, `Zephyr`, `Leda`, and `Orus` play reliably without falling back to the phone TTS engine.

### Verified
- Tested live on Android Emulator (`emulator-5554`):
  - **Voice Test (`Sikiliza sauti hii`)**: Passed (`HTTP 200` in `7.4s`, *"Sauti ya msaidizi iko tayari: Charon."*).
  - **Camera Vision (`Elezea mazingira` / `Soma`)**: Passed (`gemini-2.5-flash` `HTTP 200` in `2.8s` + `gemini-2.5-flash-preview-tts` narration).
- Built universal Android APK supporting `arm64-v8a`, `armeabi-v7a`, and `x86_64`.

---

## [2.4.4] - 2026-11-08

### Changed
- Restored original `eye-0.3.3` AI models (`gemini-2.5-flash` with `thinkingBudget: 0` for vision and `gemini-2.5-flash-preview-tts` for neural voice synthesis).
- Disabled R8 minification/resource shrinking in release builds to match original `eye-0.3.3.apk` plugin compatibility.

---

## [2.4.3] - 2026-11-07

### Changed
- Ported complete **Eye 0.3.3** module (`HomeScreen`, `ReadScreen`, `AskScreen`, `DescribeScreen`, `SettingsScreen`, `Poppins` font family, and `eye-mark.png` logo) into `lib/eye/`.
- Restored original single big-eye blinking vector `Mascot`.

---

## [2.4.2] - 2026-11-07

### Added
- Added clickable **Sera ya Faragha na Masharti / Privacy Policy & Terms** links on both `SignInScreen` and `SignUpScreen` before login.
- Added subtle non-blocking update pill alongside in-app update notifications.
