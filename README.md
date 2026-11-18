# RideConnect for KTM (iOS & iPadOS)

An advanced, high-performance companion and navigation application designed specifically for KTM motorcycle riders. Features real-time turn-by-turn navigation with **3D perspective views**, BLE TFT dashboard mirroring, Live Activities & Dynamic Island streaming, parked bike finder, and deep telemetry integration.

<p align="center">
  <img
    src="https://github.com/user-attachments/assets/3750024e-790b-497f-bbb0-9e449cc9dead"
    alt="RideConnect for KTM"
    width="500"
  />
</p>

---

## 🌟 Key Features

### 🏍️ KTM TFT Bluetooth Mirroring (BLE)
- **Turn-by-Turn Mirroring**: Transmits navigation arrows, distances, and road names directly to your KTM motorcycle's TFT dashboard (supports Duke 250/390, 390 Adventure, 250 Adventure, 790/890/1290/1390 platforms).
- **Background Bluetooth Sync**: Sustains BLE communication and navigation streaming even when your phone is locked or running other apps.
- **Auto-Connect**: Automatically discovers, pairs, and reconnects to your motorcycle when in proximity.

### 🗺️ Realistic 3D Navigation & Maps
- **Perspective 3D Camera**: When active navigation starts, the map camera automatically transitions into an immersive 3D perspective (62° pitch) aligned with your travel heading.
- **3D Buildings & Terrain**: Full 3D architectural rendering and realistic elevation in both **Day** and **Night** themes.
- **Motorcycle-Optimized Routing**: Prioritizes motorcycle-friendly routes, avoiding unpaved roads or restricted highways as configured.
- **Live Traffic Overlays**: Real-time traffic density and congestion visualization on all routes.
- **Universal Drop-Pin & Waypoints**: Tap anywhere to drop pins, search locations, or insert intermediate stops/waypoints along your route.

### 📱 Dynamic Island & Live Activities (iPhone)
- **Live Maneuver Tracking**: Glanceable next-turn arrow, remaining distance, and ETA directly on the Dynamic Island and iOS Lock Screen.
- **Smart Notification Mirroring**: Capable of capturing and converting navigation prompts from Apple Maps, Google Maps, Waze, and OsmAnd into KTM TFT BLE packets.

### 🅿️ Parked Motorcycle Location Finder
- **Automatic GPS Pinning**: Automatically records the motorcycle's exact GPS location and street address whenever Bluetooth disconnects (bike powered off) or a ride completes.
- **One-Tap Locate**: Dedicated parking icon (`🅿️`) on the map toolbar to immediately zoom and center onto your parked motorcycle.

### 📊 Ride Telemetry & Statistics
- **Auto-Recording**: Automatically tracks speed, route elevation, distance, and duration during trips.
- **GPX Import / Export**: Save, export, and review your GPX ride tracks.

### 🌐 Universal Device & Multi-Language Support
- **Universal App**: Built natively for both **iPhone** and **iPad** (`TARGETED_DEVICE_FAMILY = "1,2"`).
- **5 Languages**: Full native localization in **English**, **German (Deutsch)**, **French (Français)**, **Italian (Italiano)**, and **Spanish (Español)**.

---

## 📱 Compatibility

| Platform | Supported Versions / Models | Notes |
| :--- | :--- | :--- |
| **iPhone** | iOS 17.0+ (iPhone XS, XR, 11, 12, 13, 14, 15, 16, 17+) | Full Dynamic Island, Live Activities, Sensor & BLE support |
| **iPad** | iPadOS 17.0+ (All iPad, iPad Air, iPad Pro, iPad mini) | Full-screen stack layout, 3D MapKit, wide route display |
| **CarPlay** | Supported | In-dash display integration via `CPTemplateApplicationSceneDelegate` |

> [!NOTE]
> For outdoor riding on an iPad, **Wi-Fi + Cellular iPad models** include dedicated GPS hardware. Wi-Fi-only iPads can tether via personal hotspot to an iPhone for GPS positioning.

---

## 🏗️ Repository Architecture

The project codebase is organized under `KTMNavigationApp/`:

*   **[App](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/App)**: App lifecycle, entry points (`KTMNavigationApp.swift`, `AppDelegate.swift`), and assets.
*   **[BLE](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/BLE)**: CoreBluetooth managers, GATT profile handlers, and reconnection logic.
*   **[Data](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/Data)**: Local persistence (`SwiftData`, `UserDefaults`, `ParkedLocationManager`).
*   **[Navigation](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/Navigation)**: Navigation engine, MapKit & Valhalla providers, 3D perspective camera controls, and Live Activity managers.
*   **[Protocol](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/Protocol)**: KTM TFT BLE characteristic encoders, packet formatters, and turn icons.
*   **[Ride](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/Ride)**: Ride recording engine, GPX parsing, and trip history.
*   **[Sensor](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/Sensor)**: CoreLocation GPS, CoreMotion 6-axis gyro/accelerometer, and heading provider.
*   **[UI](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/UI)**: SwiftUI interface components, tactile KTM buttons, cut-corner shapes, and tab screens (`Dashboard`, `Navigation`, `Rides`, `Fuel`, `Settings`).
*   **[WidgetExtension](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/WidgetExtension)**: Live Activity and Dynamic Island widget extensions.

---

## 🚀 Building & Sideloading

### Prerequisites
- **macOS**: Sonoma (14.0) or Sequoia (15.0+)
- **Xcode**: 15.0 or 16.0+
- **Swift**: 5.9+

### Building the Release IPA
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

The resulting `RideConnect.ipa` is generated in the root directory.

### Sideloading to iPhone or iPad
You can install `RideConnect.ipa` using any standard sideloading utility:
- **[Sideloadly](https://sideloadly.io/)** (macOS & Windows): Drag-and-drop `RideConnect.ipa`, enter your Apple ID, and click **Start**.
- **[AltStore](https://altstore.io/)**: Open AltStore on your device, tap `+`, and select `RideConnect.ipa`.
- **[TrollStore](https://github.com/opa334/TrollStore)**: For supported iOS versions with permanent signing.
- **[Scarlet](https://usescarlet.com/)**: Direct on-device installation.

---

## 📄 License
This project is open-source and intended for the motorcycle community. Refer to repository license terms for details.
