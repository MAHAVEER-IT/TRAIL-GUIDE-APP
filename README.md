# TrailGuide Mobile Application 🧭

[![Flutter](https://img.shields.io/badge/Flutter-3.44.0-blue.svg)](https://flutter.dev/)
[![Dart](https://img.shields.io/badge/Dart-3.12.0-blue.svg)](https://dart.dev/)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

**TrailGuide** is an infrastructure-less, off-grid navigation and emergency Search & Rescue (SAR) mobile application built with **Flutter**. It enables hikers, scouts, and field researchers to navigate deep wilderness environments with **zero cellular connectivity, zero Wi-Fi, and under dense forest canopy satellite occlusions**.

---

## 🌟 Core Features

### 1. Sensor-Fusion Pedestrian Dead Reckoning (SF-PDR)
* **Dual-State Decoupling Gating**: Uses satellite GNSS in open clearings for baseline calibration, then automatically decouples to 100% on-device IMU kinematics when foliage occlusion causes Position Dilution of Precision (PDOP) $>6.5$.
* **Weinberg Gait Model**: Dynamically computes human stride lengths using vertical center-of-mass acceleration variance ($S_l = K \cdot (a_{\max} - a_{\min})^{1/4}$).
* **Tilt-Compensated Complementary Heading Filter**: Fuses high-frequency gyroscope angular rate integration ($\alpha = 0.98$) with low-frequency magnetic compass references to eliminate orientation drift without jitter.

### 2. High-Performance Offline Vector Mapping
* Renders micro-sharded offline vector maps and trails from local **GeoJSON** and **SQLite/Hive** storage at 60 FPS.
* Includes custom mapped campus terrain for **Sri Eshwar College of Engineering** (10 verified landmarks) and **Sumatra Tropical Forest Canopy**.

### 3. Decentralized Bluetooth Low Energy (BLE) Mesh DTN
* **Store-and-Forward Emergency SOS**: Operates without cell towers or satellite phones. When a distress alert is triggered, the phone broadcasts an ultra-compact 24-byte packet over BLE peripheral advertisement channels.
* **Controlled Spray-and-Wait ($L_0 = 5$)**: Propagates packets peer-to-peer across nearby mobile hiker nodes without broadcast storms.
* **Hive Database Deduplication**: Prevents duplicate relaying while human data mules transport distress beacons toward internet-connected gateway nodes.

---

## 📱 Tech Stack & Libraries

| Capability | Package / Technology |
| :--- | :--- |
| **Framework** | Flutter 3.x / Dart 3.x |
| **Sensor Fusion & IMU** | `sensors_plus` (Accelerometer, Gyroscope, Magnetometer) |
| **GNSS & Location** | `geolocator` |
| **Map Rendering** | `flutter_map`, `latlong2` |
| **BLE Mesh & Peripheral** | `flutter_blue_plus`, `flutter_ble_peripheral` |
| **Local Offline Storage**| `hive`, `hive_flutter`, `path_provider` |
| **State Management** | `provider` |
| **QR Code Scanner** | `mobile_scanner` |

---

## 🚀 Getting Started

### Prerequisites
* [Flutter SDK](https://flutter.dev/docs/get-started/install) (v3.24+ recommended)
* Android Studio / Xcode
* Android device or emulator with Bluetooth LE and IMU sensor simulation

### Installation & Run

1. **Clone the repository:**
   ```bash
   git clone https://github.com/MAHAVEER-IT/TRAIL-GUIDE-APP.git
   cd TRAIL-GUIDE-APP
   ```

2. **Install dependencies:**
   ```bash
   flutter pub get
   ```

3. **Run on a physical mobile device:**
   ```bash
   flutter run
   ```

---

## 📂 Project Architecture

```
lib/
├── main.dart                      # Application root and provider injection
├── models/
│   └── emergency_alert_model.dart # SOS packet structure & BLE serialization
├── providers/
│   └── sos_provider.dart          # Emergency dispatcher & mesh state manager
├── screens/
│   ├── landing_screen.dart        # Main tactical HUD cockpit
│   ├── offline_map_view_screen.dart # Interactive offline blueprint map
│   ├── offline_tracking_screen.dart # Live SF-PDR kinematic tracker
│   ├── qr_scanner_screen.dart     # Vector tile QR provisioner
│   └── sos_dashboard_screen.dart  # Emergency beacon control console
└── services/
    ├── ble_mesh_service.dart      # BLE advertising & background scanner
    ├── database_service.dart      # Hive local persistence & deduplication
    ├── location_service.dart      # GNSS satellite telemetry provider
    ├── pdr_sensor_fusion_service.dart # Weinberg stride & heading filter
    ├── permission_service.dart    # Android/iOS runtime permission handler
    └── sync_service.dart          # Opportunistic cloud sync gateway
```

---

## 🛰️ Cloud SAR Companion

This mobile application seamlessly pairs with the **TrailGuide Web SAR Command Center**:
* **Web Portal Repository**: [MAHAVEER-IT/TRAIL-GUIDE](https://github.com/MAHAVEER-IT/TRAIL-GUIDE)
* **Live Command Center**: [trail-guide-pearl.vercel.app/sos](https://trail-guide-pearl.vercel.app/sos)

---

## 📄 License
This project is licensed under the MIT License.
