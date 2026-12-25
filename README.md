# Kivo for iPhone

Private, zero-cloud voice dictation for iPhone — built natively in SwiftUI for iOS 18+ ([trykivo.space](https://trykivo.space)).

Kivo turns speech into clean, formatted text entirely on-device, with a system-wide Flow Keyboard, Meeting Notes, Dynamic Island Live Activities, and opt-in encrypted local peer-to-peer sync.

---

## Privacy Architecture

| Guarantee | Implementation |
| --- | --- |
| **0 bytes uploaded** | Strict on-device speech recognition (`requiresOnDeviceRecognition = true`), no accounts, no telemetry, no remote servers. |
| **0 bytes audio on disk** | Microphone audio buffers stay exclusively in RAM during capture and are discarded immediately after transcription. |
| **30-day auto-purge** | Dictation history and meeting notes expire automatically after 30 days (enforced on read/write and via `BGTaskScheduler` task `space.trykivo.ios.retention-purge`), with instant full wipe in Settings. |
| **Hardware-encrypted local vault** | Stored in App Group `group.space.trykivo.ios` with `NSFileProtectionComplete` and `isExcludedFromBackup = true` (excluded from iCloud Backup). |
| **Verified on-device engines** | Local speech engine packages are verified with pinned SHA-256 digests and excluded from backups. |

---

## Core Capabilities

- **iPhone-Only Native SwiftUI App**: Portrait-first monochrome interface (`TARGETED_DEVICE_FAMILY = 1`, iOS 18.0+, Swift 6.0).
- **6 Dictation Modes & Cleanup Pipeline**: `Standard`, `Message`, `Email`, `Notes`, `Code`, and `Raw` — with deterministic filler removal, stutter collapsing, self-correction resolution, custom vocabulary replacement, spectral speech-activity filtering, and optional on-device formatting enhancement.
- **System-Wide Flow Keyboard (`Kivo Flow`)**: Dictate into any iPhone app via the `KivoKeyboard` extension with shared App Group IPC (`group.space.trykivo.ios`), `kivo://` session warm-up, and **Dynamic Island Live Activity** (`KivoLiveActivity`) status feedback.
- **Meeting Notes**: Long-form on-device meeting capture with timestamped transcripts, summaries, key decisions, interactive action items, and Markdown export.
- **Encrypted Local P2P Cross-Device Sync**: Opt-in local Wi-Fi / Bonjour (`_kivo-sync._tcp`, `_kivo-sync._udp`) sync over TLS-encrypted MultipeerConnectivity with 6-digit pairing codes. Zero cloud relay; synced items preserve their original 30-day expiry.

### On-Device Speech Engines

| Engine | Profile | Size | Included In |
| --- | --- | --- | --- |
| **Kivo Compact** | Fast, lightweight on-device speech profile tuned for instant keyboard dictation | ~240 MB | Free, Pro |
| **Kivo Precision** | High-accuracy on-device speech profile tuned for complex vocabulary and long meetings | ~460 MB | Plus, Lifetime |

---

## Plans (StoreKit 2)

Managed natively via StoreKit 2 with no Kivo account required. Local StoreKit testing is wired to the `Kivo` scheme via [`Config/KivoStoreKit.storekit`](Config/KivoStoreKit.storekit).

| Plan | Price | Product ID | Highlights |
| --- | --- | --- | --- |
| **Free** | `$0` forever | — | On-device dictation (`Standard` & `Raw`), **Kivo Compact** |
| **Pro** | `$3 / mo` | `space.trykivo.ios.pro.monthly` | System-wide Flow Keyboard, all 6 modes, custom vocabulary, **Kivo Compact** |
| **Plus** | `$6 / mo` | `space.trykivo.ios.plus.monthly` | Everything in Pro + Meeting Notes, encrypted Local Cross-Device Sync, **Kivo Precision** |
| **Lifetime** | `$40` one-time | `space.trykivo.ios.lifetime` | Every Plus capability and **Kivo Precision** forever |

---

## Repository Layout

```text
.
├── project.yml                      # XcodeGen manifest (source of truth)
├── Kivo.xcodeproj/                  # Generated Xcode project & shared Kivo scheme
├── Config/
│   └── KivoStoreKit.storekit        # Local StoreKit 2 catalog (Pro, Plus, Lifetime)
├── Entitlements/                    # App Group & NSFileProtectionComplete entitlements
├── Kivo/                            # Main iPhone app (Dictate, Meetings, History & Words, Settings, Onboarding)
├── KivoKeyboard/                    # System-wide Flow Keyboard extension (Kivo Flow)
├── KivoLiveActivity/                # Dynamic Island & Lock Screen Live Activity (Kivo Live)
└── Packages/
    └── KivoCore/                    # Local Swift 6 package (DesignSystem, Models, Cleanup, Storage, Speech, IPC, Sync, Store, LiveActivity, Tests)
```

---

## Setup & Development

### Prerequisites

- macOS with **Xcode 16+** (iOS 18 SDK, Swift 6.0)
- [**XcodeGen**](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) — only needed when modifying `project.yml`
- A physical **iPhone running iOS 18.0+** (recommended for on-device microphone capture, Flow Keyboard IPC, Dynamic Island Live Activities, and local peer sync)

### 1. Generate the Xcode Project (XcodeGen)

`Kivo.xcodeproj` is checked in, so you can open it directly. Whenever you edit [`project.yml`](project.yml) or add/remove files, regenerate the project:

```bash
xcodegen generate
```

### 2. Run `KivoCore` Unit Tests

Verify cleanup rules, 30-day retention purging, StoreKit tier resolution, and SHA-256 integrity checks:

```bash
swift test --package-path Packages/KivoCore
```

### 3. Build & Run on a Physical iPhone

1. **Configure Signing & App Group**:
   - Update `DEVELOPMENT_TEAM` (and `bundleIdPrefix` / App Group if using a personal Apple Developer account) in [`project.yml`](project.yml), then run `xcodegen generate` — or configure **Signing & Capabilities** in Xcode for all three targets (`Kivo`, `KivoKeyboard`, `KivoLiveActivity`) with matching App Group IDs.
2. **Prepare Your iPhone**:
   - Connect your iPhone to your Mac and enable **Developer Mode** (*Settings → Privacy & Security → Developer Mode*).
3. **Build & Install**:
   - Open `Kivo.xcodeproj`, select the **`Kivo`** scheme, pick your connected iPhone, and press **`⌘R`**.
   - On first install with a personal team, trust the developer certificate on iPhone (*Settings → General → VPN & Device Management*).
   - For a command-line device build check:
     ```bash
     xcodebuild -project Kivo.xcodeproj -scheme Kivo -destination 'generic/platform=iOS' build
     ```
4. **Enable Flow Keyboard on iPhone**:
   - Go to *Settings → General → Keyboard → Keyboards → Add New Keyboard → **Kivo Flow***.
   - Tap **Kivo Flow** and enable **Allow Full Access** (required by iOS for local App Group IPC between the keyboard extension and host app; Kivo remains strictly offline with 0 bytes uploaded).
5. **Test Subscriptions Locally**:
   - The shared `Kivo` scheme automatically attaches `Config/KivoStoreKit.storekit` for offline StoreKit 2 purchase and restore verification.
