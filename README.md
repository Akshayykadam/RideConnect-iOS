
# KTM Navigation App (iOS)

An iOS application designed for KTM motorcycle riders, providing turn-by-turn navigation, real-time telemetry, sensor monitoring, and BLE (Bluetooth Low Energy) connectivity to the motorcycle's dashboard or head unit.

<p align="center">
  <img
    src="https://github.com/user-attachments/assets/3750024e-790b-497f-bbb0-9e449cc9dead"
    alt="photo-collage"
    width="500"
  />
</p>

## Features

- 🏍️ **BLE Connectivity**: Connects directly to KTM motorcycle head units via Bluetooth Low Energy (BLE) to sync route information and receive telemetry.
- 🗺️ **Navigation**: Turn-by-turn navigation, map views, and routing optimization designed for motorcycle rides.
- 📊 **Telemetry & Sensor Tracking**: Real-time logging and display of ride telemetry (speed, RPM, fuel level, etc.) fetched from the bike.
- 🌦️ **Weather Integration**: Provides real-time weather information and forecasts along the route to keep riders prepared.
- 🛣️ **Ride Management**: Track and save ride history, route statistics, and performance logs.

## Repository Architecture

The project codebase is organized under `KTMNavigationApp` as follows:

*   **[App](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/App)**: App entry points (`KTMNavigationApp.swift`, `AppDelegate.swift`) and assets.
*   **[BLE](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/BLE)**: Bluetooth Low Energy manager and peripheral/central connection profiles.
*   **[Data](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/Data)**: Local persistence (e.g., CoreData or SwiftData) and data storage layers.
*   **[Navigation](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/Navigation)**: Map renderers, route planning, and navigation logic.
*   **[Protocol](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/Protocol)**: Protocol specifications and payload encoders/decoders for communication.
*   **[Ride](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/Ride)**: Ride session tracking, start/stop logic, and ride metrics.
*   **[Sensor](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/Sensor)**: Phone sensors integration (GPS, Accelerometer, Gyroscope).
*   **[Services](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/Services)**: Core background services and API clients.
*   **[Telemetry](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/Telemetry)**: Telemetry processing, data stream handling, and analysis.
*   **[UI](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/UI)**: SwiftUI views, dashboard layouts, charts, and navigation prompts.
*   **[Weather](file:///Users/akshaykadam/Documents/Apps/KTM%20Navigation%20App%20Ios/KTMNavigationApp/Weather)**: Weather API clients, location forecasting, and weather overlays.

## Requirements

- **macOS**: 13.0 or later (for development)
- **Xcode**: 15.0 or later
- **Swift**: 5.9 or later
- **iOS Target**: iOS 16.0 or later (or as configured in `KTMNavigationApp.xcodeproj`)

## Getting Started

1. **Clone the Repository**:
    ```bash
    git clone https://github.com/your-username/KTM-Navigation-App-Ios.git
    cd KTM-Navigation-App-Ios
    ```
2. **Open the Project**:
    Open `KTMNavigationApp.xcodeproj` in Xcode.
3. **Build & Run**:
    Select a target device (e.g., iPhone simulator or connected physical iPhone) and press `⌘R` (Cmd + R) to build and run the app.
