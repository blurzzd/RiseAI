# RiseAI

**RiseAI (v1.2.0)** is an independent, local-first iOS wake-up alarm and morning-habit application powered by live multimodal AI verification — supporting **Google Gemini**, **OpenAI**, **Anthropic**, **DeepSeek**, and **Custom OpenAI-Compatible Providers**, with both automatic iOS language detection and an **in-app language switcher** for **English**, **German**, **French**, and **Hungarian**.

Instead of letting you silence an alarm half-asleep, RiseAI keeps your alarm active until you complete a real-world mission — such as stepping outside to photograph the real sky, walking to another room to capture a household object, completing CoreMotion-tracked physical reps, or finishing a timed morning routine.

---

## Key Features

- **Multi-Provider AI Photo Verification (Bring Your Own Key)**
  - Supports **Google Gemini**, **OpenAI**, **Anthropic (Claude)**, **DeepSeek**, and **Custom OpenAI-Compatible Providers** (custom Base URL + API key, e.g., OpenRouter, Groq, Together, xAI, Ollama/vLLM).
  - **Outdoor Sky**: Verify real outdoor sky rather than an indoor ceiling or blue screen.
  - **Outdoor Scene**: Capture an exterior street, yard, courtyard, or horizon view.
  - **Nature Snapshot**: Photograph real outdoor trees, foliage, or natural surroundings.
  - **Household Object**: Locate and capture a configurable everyday item (coffee mug, toothbrush, kettle, keys, or custom item).
  - **Another Room**: Leave your bedroom and verify a specific item in another room.
  - **Visual Challenge**: Complete a customizable real-world visual prompt.
- **Automatic & In-App Language Switching**
  - Follows your iPhone's system language by default, or switch instantly inside **Settings → Experience → Language** (and directly during Onboarding) between **System (iPhone)**, **English**, **Deutsch (German)**, **Français (French)**, and **Magyar (Hungarian)**.
- **Sensor & Routine Missions**
  - **Physical Reps**: CoreMotion accelerometer tracking for bodyweight squats, jumping jacks, morning steps, or energizing shakes with configurable reps and difficulty thresholds.
  - **Morning Routine**: Configurable ordered checklist with per-step countdown timers and optional AI photo confirmation at the end.
- **Complete Alarm System**
  - Create, edit, delete, and toggle multiple independent alarms with distinct missions, difficulties, labels, weekday repeat schedules, bundled custom alarm tones, and snooze limits.
  - Native **Apple AlarmKit** integration on iOS 26+ with automatic **Time-Sensitive Local Notification + continuous in-app AVAudioPlayer** fallback on iOS 17–25 or unsigned sideloaded builds.
- **Local-First & Privacy-Focused**
  - No developer backend, no account creation, no analytics, and no tracking.
  - Your Gemini API key is stored exclusively in the encrypted **iOS Keychain** (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`).
  - Live mission photographs are discarded immediately after verification unless you explicitly opt in to local thumbnail history in Settings.
- **Streaks & Statistics**
  - Track your daily morning streak, best streak, average attempts, average AI confidence, mission breakdown, and local verification log.

---

## Interface & Screens

RiseAI is built with native SwiftUI using an original **Dawn Telemetry** design system supporting both Light and Dark themes:

| Screen | Description |
| :--- | :--- |
| **Onboarding & Privacy Guide** | Multi-step introduction explaining AI photo transmission to Google Gemini, anti-replay limitations, alarm/camera permissions, and live API key validation. |
| **Home Dashboard** | Live clock, next scheduled alarm hero card with countdown and quick test trigger, morning streak tiles, active alarm toggles, and recent mission log. |
| **Alarm List & Editor** | Full alarm CRUD, native time wheel, weekday presets, bundled alarm sound previews, snooze caps, and modular mission picker. |
| **Active Alarm & Live Camera** | Full-screen, swipe-locked wake-up alert (`interactiveDismissDisabled`), live `AVCaptureSession` camera (no gallery picker), and animated Gemini verification results. |
| **Streaks & Settings** | Morning streak analytics, Keychain API key management (change, test, remove), dynamic Gemini model selector, Alarm Engine status, and privacy controls. |

> _Tip: After sideloading RiseAI on your iPhone, you can capture screenshots and place them in `docs/screenshots/` to showcase your setup._

---

## Architecture

```mermaid
flowchart TD
    UI[SwiftUI Views\nHome · Alarms · ActiveAlarm · Stats · Settings] --> State[AppState & UserPreferencesStore]
    State --> Store[AlarmStore\nSwiftData Local Persistence]
    State --> Coord[AlarmCoordinator]
    Coord -->|iOS 26+ entitled| AK[AlarmKitScheduler\nAlarmManager]
    Coord -->|iOS 17-25 / fallback| UN[NotificationAlarmScheduler\nUNUserNotificationCenter]
    Coord --> Audio[AlarmAudioEngine\nAVAudioPlayer + Haptics]
    UI --> Verifiers[Modular Mission Verifiers]
    Verifiers --> Photo[PhotoMissionVerifier\nLiveCamera + ImageProcessor + AntiReplayGuard]
    Verifiers --> Motion[PhysicalMissionVerifier\nCoreMotion Tracker]
    Verifiers --> Routine[RoutineMissionVerifier\nTimed Checklist]
    Photo --> Gemini[GeminiAPIService\nHTTPS v1beta REST + Structured JSON]
    Gemini --> Keychain[KeychainService\nApple Security.framework]
    Gemini -->|Direct from Device| GoogleAPI[(Google Gemini API)]
```

### Technology Stack

- **Language & UI**: Swift, SwiftUI (iOS 17.0+ deployment target, compiled with iOS 26 SDK)
- **Persistence**: SwiftData (`AlarmItem`, `MissionHistoryRecord`) + `UserDefaults` for non-sensitive UI preferences
- **Secrets Storage**: Apple Keychain (`Security.framework`)
- **Alarms & Audio**: `AlarmKit` (weak-linked for iOS 26+), `UserNotifications` fallback, `AVFoundation`
- **Camera & Sensors**: `AVFoundation` live `AVCaptureSession`, `CoreMotion`, `CryptoKit` (SHA-256 anti-replay)
- **AI Verification**: Direct HTTPS calls to `https://generativelanguage.googleapis.com/v1beta` with `responseMimeType: "application/json"` and `responseSchema`
- **CI/CD**: GitHub Actions (`macos-26`), XcodeGen, `xcodebuild` unsigned IPA packaging

---

## AI Provider & API Key Setup

RiseAI uses a **Bring Your Own Key (BYOK)** model and never bundles a developer API key. Each provider's API key is stored independently in the encrypted **iOS Keychain** (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`).

Supported providers:
- **Google Gemini** (`https://generativelanguage.googleapis.com/v1beta`, `x-goog-api-key`)
- **OpenAI** (`https://api.openai.com/v1`, `Authorization: Bearer`)
- **Anthropic** (`https://api.anthropic.com/v1`, `x-api-key` + `anthropic-version`)
- **DeepSeek** (`https://api.deepseek.com/v1`, OpenAI-compatible)
- **Custom Provider** — enter any OpenAI-compatible Base URL (e.g., `https://openrouter.ai/api/v1`) and API key

1. Launch RiseAI and complete onboarding — or open **Settings → AI Verification Provider**.
2. Choose your preferred provider (for Custom Provider, also enter your provider's Base URL).
3. Paste your API key and tap **Validate & Save Key**.
4. RiseAI verifies connectivity directly against your chosen provider, loads available models, and saves your key securely in the iOS Keychain.
5. Select any available vision-capable model or type a custom model ID.

> **API Usage & Billing Notice**: You supply your own API key(s) and are solely responsible for any applicable API usage fees or quota limits billed by your chosen AI provider.

---

## Privacy & Verification Transparency

- **Direct-to-Google Photo Transmission**: When you complete a photo mission, the freshly captured JPEG (resized to max 1024px with EXIF/GPS metadata stripped) is sent directly from your iPhone to Google's Gemini API using your own API key.
- **No RiseAI Server**: RiseAI does not operate a backend server and collects zero analytics or crash telemetry.
- **Photo Retention**: Captured photos are discarded immediately after verification. You can optionally enable local compressed thumbnails in **Settings → Privacy & Data Controls** and delete all history at any time.
- **No Logging of Secrets or Photos**: RiseAI never writes API keys or image data to `UserDefaults`, files, console logs, or GitHub.
- **Honest AI Verification Limitations**: RiseAI enforces live camera capture (no photo library access), capture freshness windows (45 seconds), SHA-256 duplicate-frame rejection, and anti-screen/anti-ceiling Gemini prompting. However, **no image recognition model can cryptographically prove physical outdoor presence** (for example, an ultra-bright high-resolution display might occasionally fool vision models). RiseAI is designed as an intelligent accountability tool, not a cryptographic proof system.

---

## Local Development

### Prerequisites

- macOS with **Xcode 26+** (or Xcode 16+ if building without AlarmKit SDK symbols)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

### Build & Run Locally

```bash
git clone https://github.com/blurzzd/RiseAI.git
cd RiseAI
xcodegen generate --spec project.yml
open RiseAI.xcodeproj
```

Select the `RiseAI` scheme and run on an iOS Simulator or physical iPhone. Note that live camera capture and CoreMotion rep tracking require a physical device.

### Running Tests

```bash
xcodebuild test \
  -project RiseAI.xcodeproj \
  -scheme RiseAI \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

---

## GitHub Actions & Unsigned IPA Installation

Every push to `main` and every pull request runs the **Build & Test RiseAI (Unsigned IPA)** GitHub Actions workflow on `macos-26`:

1. Generates `RiseAI.xcodeproj` via XcodeGen.
2. Resolves Swift package dependencies.
3. Runs the automated unit test suite (`RiseAITests`) and UI launch test (`RiseAIUITests`).
4. Compiles `RiseAI` in `Release` configuration for `generic/platform=iOS` with `CODE_SIGNING_ALLOWED=NO`.
5. Packages `Payload/RiseAI.app` into a verified `RiseAI-unsigned.ipa` archive and uploads it as **`RiseAI-Unsigned-IPA`**.

### How to Download & Sideload the Unsigned IPA

> **Important**: An unsigned `.ipa` **cannot** be installed directly on a standard, non-jailbroken iPhone without signing it first using your own Apple ID or developer certificate.

1. Open this repository on GitHub and click the **Actions** tab.
2. Select the latest successful **Build & Test RiseAI (Unsigned IPA)** workflow run.
3. Scroll down to the **Artifacts** section and download **`RiseAI-Unsigned-IPA`**.
4. Unzip the downloaded archive to extract `RiseAI-unsigned.ipa`.
5. Sign and install `RiseAI-unsigned.ipa` onto your iPhone using your preferred sideloading tool and your own signing credentials, such as:
   - **AltStore** or **SideStore**
   - **Sideloadly**
   - **Feather** / **ESign** (with your own certificate)
   - **Xcode / ios-app-signer** (with your Apple Developer account)
6. On your iPhone, trust your developer profile under **Settings → General → VPN & Device Management** (if using a free personal Apple ID), then launch RiseAI.

---

## Known iOS Limitations

1. **AlarmKit Entitlements on Sideloaded Builds**: Apple's `AlarmKit` (iOS 26+) provides system-level alarms that bypass Silent and Focus modes, but requires Apple's AlarmKit capability/entitlement when signed. On iOS 17–25 or on free-account sideloaded builds where AlarmKit authorization is unavailable, RiseAI automatically falls back to **Time-Sensitive Local Notifications** plus its continuous in-app `AVAudioPlayer` alarm engine and displays the active mode in **Settings → Alarm Engine**.
2. **Local Notification Constraints (Fallback Mode)**: iOS limits custom notification sounds to 30 seconds per alert and can mute notifications if Silent Mode or Focus blocks them unless you allow Time-Sensitive Notifications for RiseAI in iOS Settings.
3. **Force-Quitting the App**: If an app is force-quit by the user while using local notification fallback, continuous in-app looping audio resumes once you tap the notification to open RiseAI.
4. **Network Connectivity for AI Missions**: Photo missions require an active internet connection to contact Google's Gemini API. RiseAI **never** dismisses an alarm due to a network timeout or API failure; you can retry once connectivity returns.
5. **Simulator Hardware Limits**: The iOS Simulator lacks a physical camera and CoreMotion accelerometer; use a physical iPhone to test live photo capture and motion reps.

---

## Troubleshooting

- **"Invalid Gemini API key" during setup**: Confirm you copied the full key from [Google AI Studio](https://aistudio.google.com/apikey) with no extra characters and that the Generative Language API is enabled for your key.
- **"Selected Gemini model is unavailable"**: Open **Settings → Google Gemini API**, tap **Test Connection** to refresh the live model list from Google, and pick an active model (such as `gemini-2.5-flash`).
- **Alarm did not ring loudly in Fallback mode**: Check **iOS Settings → Notifications → RiseAI** and enable **Allow Notifications**, **Time-Sensitive Notifications**, and **Sounds**, and ensure Silent Mode is off.
- **Camera shows permission denied**: Open **iOS Settings → RiseAI → Camera** and enable camera access.
- **Photo rejected repeatedly**: Move to brighter lighting, avoid pointing at screens/windows with glare, hold steady so the subject is sharp, or adjust the mission difficulty in the alarm editor.

---

## License

Released under the [MIT License](LICENSE).
