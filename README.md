# RideConnect for KTM (iOS & iPadOS)

<p align="center">
  <a href="https://github.com/Akshayykadam/RideConnect-iOS/releases/download/v0.4.4/RideConnect.ipa">
    <img src="https://img.shields.io/badge/Direct_Download-RideConnect.ipa_(v0.4.4)-FF6600?style=for-the-badge&logo=apple&logoColor=white" alt="Download IPA" />
  </a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/version-v0.4.4-orange.svg" alt="Version" />
  <img src="https://img.shields.io/badge/platform-iOS_%7C_iPadOS_17.0+-blue.svg" alt="Platform" />
  <img src="https://img.shields.io/badge/license-MIT-green.svg" alt="License" />
</p>

An advanced companion and navigation application designed specifically for KTM motorcycle riders. Features real-time turn-by-turn navigation with 3D perspective views, BLE TFT dashboard mirroring, Live Activities and Dynamic Island streaming, parked motorcycle finder, and comprehensive ride telemetry.

<p align="center">
  <img
    src="https://github.com/user-attachments/assets/3750024e-790b-497f-bbb0-9e449cc9dead"
    alt="RideConnect for KTM"
    width="500"
  />
</p>

<p align="center">
  <strong><a href="https://github.com/Akshayykadam/RideConnect-iOS/releases/download/v0.4.4/RideConnect.ipa">Click here to download RideConnect.ipa (v0.4.4)</a></strong>
</p>

---

## Key Features

### KTM TFT Bluetooth Mirroring (BLE)
- **Turn-by-Turn Mirroring**: Transmits navigation arrows, distances, and road names directly to your KTM motorcycle TFT dashboard (supports Duke 250/390, 390 Adventure, 250 Adventure, 790/890/1290/1390 platforms).
- **Background Bluetooth Sync**: Sustains BLE communication and navigation streaming even when your device is locked or running other applications.
- **Auto-Connect**: Discovers, pairs, and reconnects to your motorcycle automatically when in proximity.

### Realistic 3D Navigation and Maps
- **Perspective 3D Camera**: When active navigation starts, the map camera automatically transitions into an immersive 3D perspective (62-degree pitch) aligned with your travel heading.
- **3D Buildings and Terrain**: Full 3D architectural rendering and realistic elevation in both Day and Night themes.
- **Motorcycle-Optimized Routing**: Prioritizes motorcycle-friendly routes, avoiding unpaved surfaces or restricted highways according to user settings.
- **Live Traffic Overlays**: Real-time traffic density and congestion visualization across all routes.
- **Drop-Pin and Waypoints**: Tap anywhere to drop pins, search locations, or insert intermediate stops along your route.

### Dynamic Island and Live Activities (iPhone)
- **Live Maneuver Tracking**: Glanceable next-turn arrow, remaining distance, and ETA directly on the Dynamic Island and iOS Lock Screen.
- **Notification Mirroring**: Captures and converts navigation prompts from Apple Maps, Google Maps, Waze, and OsmAnd into KTM TFT BLE packets.

### Parked Motorcycle Location Finder
- **Automatic GPS Pinning**: Automatically records the motorcycle exact GPS location and street address whenever Bluetooth disconnects (bike powered off) or a ride completes.
- **One-Tap Locate**: Dedicated parking icon on the map toolbar to immediately zoom and center onto your parked motorcycle.

### Ride Telemetry and Statistics
- **Auto-Recording**: Automatically tracks speed, route elevation, distance, and duration during trips.
- **GPX Import and Export**: Save, export, and review your GPX ride tracks.

### Universal Device and Multi-Language Support
- **Universal Application**: Built natively for both iPhone and iPad (TARGETED_DEVICE_FAMILY = "1,2").
- **Five Languages**: Full native localization in English, German (Deutsch), French (Français), Italian (Italiano), and Spanish (Español).

---

## Compatibility

| Platform | Supported Versions / Models | Notes |
| :--- | :--- | :--- |
| **iPhone** | iOS 17.0+ (iPhone XS, XR, 11, 12, 13, 14, 15, 16, 17+) | Full Dynamic Island, Live Activities, Sensor and BLE support |
| **iPad** | iPadOS 17.0+ (All iPad, iPad Air, iPad Pro, iPad mini) | Full-screen stack layout, 3D MapKit, wide route display |
| **CarPlay** | Supported | In-dash display integration via CPTemplateApplicationSceneDelegate |

> [!NOTE]
> For outdoor riding on an iPad, Wi-Fi + Cellular iPad models include dedicated GPS hardware. Wi-Fi-only iPads can tether via personal hotspot to an iPhone for continuous GPS positioning.

---

## Repository Architecture

The project codebase is organized under `KTMNavigationApp/`:

*   **App**: Application lifecycle, entry points (`KTMNavigationApp.swift`, `AppDelegate.swift`), and assets.
*   **BLE**: CoreBluetooth managers, GATT profile handlers, and reconnection logic.
*   **Data**: Local persistence (SwiftData, UserDefaults, `ParkedLocationManager`).
*   **Navigation**: Navigation engine, MapKit and Valhalla providers, 3D perspective camera controls, and Live Activity managers.
*   **Protocol**: KTM TFT BLE characteristic encoders, packet formatters, and turn icons.
*   **Ride**: Ride recording engine, GPX parsing, and trip history.
*   **Sensor**: CoreLocation GPS, CoreMotion 6-axis gyro/accelerometer, and heading provider.
*   **UI**: SwiftUI interface components, tactile KTM buttons, cut-corner shapes, and tab screens (Dashboard, Navigation, Rides, Fuel, Settings).
*   **WidgetExtension**: Live Activity and Dynamic Island widget extensions.

---

## Direct Download and Installation

### Direct Download
Download the latest pre-compiled Release IPA directly from GitHub Releases:
- **[Download RideConnect.ipa (v0.4.4)](https://github.com/Akshayykadam/RideConnect-iOS/releases/download/v0.4.4/RideConnect.ipa)**
- **[Latest Release Page](https://github.com/Akshayykadam/RideConnect-iOS/releases/latest)**

### Sideloading to iPhone or iPad
Install `RideConnect.ipa` using any standard sideloading utility:
- **Sideloadly** (macOS and Windows): Drag-and-drop `RideConnect.ipa`, enter your Apple ID, and click **Start**.
- **AltStore**: Open AltStore on your device, tap `+`, and select `RideConnect.ipa`.
- **TrollStore**: For supported iOS versions with permanent signing.
- **Scarlet**: Direct on-device installation.

---

## Building from Source

### Prerequisites
- macOS: Sonoma (14.0) or Sequoia (15.0+)
- Xcode: 15.0 or 16.0+
- Swift: 5.9+

### Build and Package Commands
Run the automated build and packaging commands in Terminal:

```bash
# 1. Compile Release binary for iOS Device (arm64)
xcodebuild -scheme KTMNavigationApp \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build

# 2. Package into IPA
rm -rf build/ipa_staging && mkdir -p build/ipa_staging/Payload
cp -R "build/DerivedData/Build/Products/Release-iphoneos/KTMNavigationApp.app" build/ipa_staging/Payload/
cd build/ipa_staging && zip -r -q ../../RideConnect.ipa Payload && cd ../..
rm -rf build/ipa_staging
```

---

## License
This project is open-source and intended for the motorcycle community. Refer to repository license terms for details.
