# FrozenGuard — 24/7 Preventative Maintenance & Spoilage Prevention

A simple, ultra-clean Material 3 Flutter mobile application helping cold-storage warehouse owners and technicians in Egypt prevent product spoilage and compressor burnout 24/7.

## Core Capabilities
- **Per-Fridge 24/7 IoT Monitoring (`#FG-01`..`#FG-04`):** Live online/offline indicators (`Live • 24/7` vs `Offline`), green-to-red health bars, current temperatures, and plain-language badges.
- **Early-Alert Notification System:**
  - **Pinned Early Alert Banner** on the Home screen highlighting urgent action windows and EGP stock loss prevented.
  - **In-App Top Alert Popup** with one-tap `"View"` navigation + native Android/iOS OS notifications via `flutter_local_notifications` (with safe Web/Desktop fallback).
  - **False-Alarm Suppression:** Open doors trigger a gentle `"Close Door"` notice rather than a false mechanical burnout/spoilage alarm.
  - **Notification Center (Bell Icon):** Reverse-chronological alert history with unread counter badge, severity color dots, timestamps, and `"Mark All Read"`.
- **2-Part Loss-Prevention Guidance:** Every Fridge Details screen gives clear **Step 1 — Protect Stock** and **Step 2 — Fix Machine** actions, plus one-tap **"Mark Maintenance Done"** with a **Before vs. After** saved stock & monthly EGP confirmation card.
- **English / Egyptian-Friendly Arabic Toggle:** Instant `EN` / `عربي` switch with automatic `LTR` / `RTL` layout directionality and EGP (`ج.م`) formatting.
- **Live MQTT (`mqtt_client ^10.14.0`) + Built-in Demo Mode:** Connects to `broker.hivemq.com:1883` (`warehouse/+/status`) or simulates 5 one-tap states (`Healthy`, `Coil Icing`, `Motor Overheating`, `Gas Leak`, `Door Open`) offline.

## Incoming MQTT JSON Schema
```json
{
  "unit_id": "fridge_01",
  "device_id": "FG-01",
  "online": true,
  "health_score": 62,
  "severity": "warning",
  "fault_type": "Condenser Coil Icing",
  "confidence": 0.91,
  "stock_at_risk_egp": 180000,
  "wasted_egp_monthly": 3200,
  "time_to_action": "4 hours",
  "stock_guidance": "Keep door sealed and prepare backup cold storage.",
  "maintenance_guidance": "Defrost and clean condenser coils before compressor overheats.",
  "telemetry": {"temp_c": -14.2, "compressor_amps": 18.4, "vibration_mms": 2.1, "door_open": false}
}
```
