# FrozenGuard

A super simple, ultra-clean Material 3 Flutter mobile app for AI-powered preventative maintenance of industrial refrigerators in cold-storage warehouses in Egypt.

## Features
- **1-Second Visual Clarity:** Intuitive Green (`80–100%`), Amber (`50–79%`), and Red (`0–49%`) status coding with plain-language badges (`Healthy`, `Clean Coils`, `Gas Leak`, `Motor Vibration`, `Close Door`).
- **Bilingual (English / Egyptian-Friendly Arabic):** One-tap `EN` / `عربي` toggle in the top bar with automatic `LTR` / `RTL` layout switching and EGP (`ج.م`) currency formatting.
- **Built-in Offline Demo Mode (Default):** 5 one-tap simulation chips (`Healthy`, `Coil Icing`, `Gas Leak`, `Motor Vibration`, and `Door Open` with false-alarm suppression).
- **Live MQTT Mode (`mqtt_client ^10.14.0`):** Connects to `broker.hivemq.com:1883` (`warehouse/+/status`) to stream external Python ML predictions in real time.
- **One-Tap Maintenance Reset:** `"Mark Maintenance Done"` resets the cold room to Healthy (`96%`) and displays a **Before vs. After** monthly EGP savings confirmation card.

## Incoming MQTT JSON Schema
```json
{
  "unit_id": "cold_room_01",
  "health_score": 62,
  "severity": "warning",
  "fault_type": "Condenser Coil Icing",
  "confidence": 0.91,
  "wasted_egp_monthly": 3200,
  "stock_at_risk_egp": 180000,
  "time_to_action": "48 hours",
  "recommended_action": "Clean condenser coils",
  "telemetry": {
    "temp_c": -14.2,
    "compressor_amps": 18.4,
    "vibration_mms": 2.1,
    "door_open": false
  }
}
```

## Run
```powershell
flutter run -d chrome
# or on connected Android phone (fast ARM64 release build):
flutter run --release --target-platform android-arm64
```
