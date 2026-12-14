# FrozenGuard — 24/7 Frozen Produce Cold-Storage Monitoring & Preventative Maintenance

A Material 3 Flutter mobile application helping **frozen fruits and vegetables cold-storage warehouses** (`مخازن وثلاجات الخضار والفواكه المجمدة`) in Egypt prevent product spoilage and compressor burnout 24/7, backed by **Firebase Authentication**, **Cloud Firestore**, and a **Backend-First Dual-Engine Architecture**.

## Confirmed Hardware & Telemetry Specification
- **ESP32 Telemetry Cadence:** Every **1 minute** (`samplingIntervalSec = 60`).
  - *Internal High-Rate Transition Tracking:* The ESP32 samples compressor current transitions internally at a higher sub-second rate between 1-minute publishes (`esp32_starts`, `esp32_run_s`) so start counts per hour and minimum run times remain accurate.
- **AI Model Prediction Cadence:** Every **15 minutes** (`aiPredictionIntervalMin = 15`).
- **Healthy Baseline Window:** **14 days** of healthy operation (`minBaselineDays = 14`).
- **Supported Sensor Fields (all nullable when missing):**
  - `ambient_temp_c` — Room / cold-store temperature (included in hardware design)
  - `power_w` — Active electrical power in Watts (included)
  - `power_factor` — Power factor (included) paired with explicit `power_factor_source` (`measured` vs `estimated`) badged in Unit Detail (`Measured` / `Estimated`, `مقاس` / `تقديري`)
  - `fan_rpm` — Fan rotational speed in RPM (included in full AI design; optional/nullable)
  - `vibration_g` — Mechanical vibration in `g` (included in full AI design; optional/nullable)
- **Hardware Non-Assumptions:**
  - **Pressure sensors:** **NOT present** (no discharge/suction pressure or refrigerant line inputs are expected or displayed).
  - **Fan-compressor circuit sharing:** **NOT confirmed** whether evaporator/condenser fans share the same electrical circuit as the compressor (`MeteredLoadScope.unverified` by default — never assumed).
- **Strict Null Safety:** Any missing or unavailable sensor or model field stays `null` and renders as **`Unavailable`** (`غير متاح`) — never falling back to healthy defaults, `0`, or `100%`.

## Dual-Engine Architecture (Backend-First + Offline Demo Fallback)

FrozenGuard combines **two complementary backend-executed engines** so monitoring and alerting continue 24/7 even when the Flutter app is closed:

1. **Rule-Based Engine (`R1`–`R10`):** Abnormal behavior detection, sourced compressor cycling limits, and transparent reading interpretation with explicit input/circuit gating.
2. **AI Engine (XGBoost Stage 1 + Stage 2):**
   - **Stage 1 — Early Warning:** Component anomaly score (`part_score`) and estimated lead time before degradation (`lead_h`).
   - **Stage 2 — Suspected Fault Classification:** Classifies across the 5 suspected fault classes (`COND_DIRT`, `COMP_DEGRAD`, `COMP_WEAR`, `FAN_DEGRAD`, `DEFROST_FAIL`) plus `NORMAL` (`code_score`, optional `fault_type`).
   - Every AI diagnosis in English and Arabic is explicitly framed as a **suspected / likely fault** (`Suspected Fault (Model Prediction)` / `عطل محتمل (تنبؤ الموديل)`), never as a confirmed physical root cause.

**Flutter App Responsibilities:**
- Real-time display clearly separating **AI Model Diagnosis (Stage 1 & Stage 2)** from **Rule-Based Observations (`R1`–`R10`)** and **Rule Gating Status** on Unit Detail and Alert Detail.
- Offline-first local caching (`SharedPreferences` 15-day compacted ring buffer + Cloud Firestore sync).
- Push / local notification policy enforcement (6 h warning cooldown, 30 min urgent cooldown, 22:00–06:00 quiet hours bypassed by urgent alerts, 7-day rule mute on reasoned dismiss).
- **Offline Demo Mode Fallback** (`MockMlAlertRepository` + deterministic `R1`–`R10` isolate evaluator) for frozen produce rooms (Frozen Strawberries, Frozen Peas & Sweet Corn, Frozen Mango & Guava, Frozen Okra & Spinach).

## Rule-Based Engine (`R1`–`R10`) & Gating Behavior

Thresholds below are the defaults in `UnitClampConfig`; editable values are persisted per unit. `R1`–`R6` require a learned **14-day** healthy baseline. Vendor references are model-specific: BITZER operating instructions state 6–8 starts per hour and 5 minutes desired minimum operating time for the covered compressor family ([BITZER operating instructions](https://www.bitzer.de/shared_media/documentation/sb-510-3.pdf)); Copeland's 12 cycles/hour and 10-second recommendation is for reciprocating compressors in its system design guidance ([Copeland guide](https://webapps.copeland.com/online-product-information/Publication/LaunchPDF?Index=AEB&PDF=1362)). The -18 °C storage reference comes from Codex/FAO guidance for quick-frozen foods ([FAO/WHO Codex](https://www.fao.org/fao-who-codexalimentarius/sh-proxy/en/?lnk=1&url=https%253A%252F%252Fworkspace.fao.org%252Fsites%252Fcodex%252FMeetings%252FCX-805-01%252Fal31_25e.pdf)). All other numerical limits are **indicative and unvalidated** config rules of thumb.

| Rule | Implemented trigger threshold | Required inputs & gating behavior | Source / status |
| --- | --- | --- | --- |
| **R1** | Steady power >= 3% below baseline and duty or run time >= 10% above baseline | Requires `power_w`, `ambient_temp_c`, and `>= 14d` baseline; otherwise `Disabled – missing input` | Indicative, unvalidated config |
| **R2** | Power >= 5% up and duty >= 10% up with stable room temperature | Requires `power_w`, `ambient_temp_c`, and `>= 14d` baseline; otherwise `Disabled – missing input` | Indicative, unvalidated config |
| **R3** | Abrupt power step >= 8% or shared-feed fan step drop >= 91 W, with duty rise >= 8% | **Stays `Disabled – circuit unverified`** (`معطلة – دائرة المروحة غير مؤكدة`) unless shared fan-compressor circuit is explicitly verified (`wholeFeed`) | Indicative, unvalidated config |
| **R4** | >= 2 missed/truncated defrosts in 24 h plus duty rise >= 10% | Requires `power_w` and `>= 14d` baseline; otherwise `Disabled – missing input` | Indicative, unvalidated config |
| **R5** | >= 2 monotonic duty-creep days; duty rise >= 10%; power change within `(-3%, +5%)` | Requires `power_w` and `>= 14d` baseline; otherwise `Disabled – missing input` | Indicative, unvalidated config |
| **R6** | Run-time/pull-down degradation >= 12 percentage points above power change | Requires `power_w` and `>= 14d` baseline; otherwise `Disabled – missing input` | Indicative, unvalidated config |
| **R7** | Zero current during cooling demand >= 35 min, or >= 3 rapid trips | Requires `power_w` and `ambient_temp_c`/cooling demand; otherwise `Disabled – missing input` | -18 °C anchor sourced (FAO Codex); 35 min & trip count indicative |
| **R8** | BITZER preset: 8 starts/h warning, 15/h urgent, 3 min min-run, 10 s min-off. Copeland: 12 starts/h, 16/h urgent, 2 min min-run, 10 s min-off | Requires `power_w` (uses ESP32 internal high-rate start/runtime counters when present); otherwise `Disabled – missing input` | BITZER / Copeland sourced limits (urgent ceilings indicative) |
| **R9** | Sensor contradiction >= 15 min, flatline detection, or PF outside `(0.05, 1.0]` | **Dynamically enabled** whenever `ambient_temp_c` and `power_w` are non-null; `Disabled – missing input` when `ambient_temp_c` or `power_w` is missing | Indicative, unvalidated config; informational only |
| **R10** | Direct fan speed `fan_rpm < 900 RPM` or mechanical vibration `vibration_g > 0.85 g` | **Dynamically enabled** only when optional `fan_rpm` or `vibration_g` is non-null (no shared-circuit assumption); otherwise `Disabled – missing input` | Indicative, unvalidated config |

## Firebase Backend (`frozenguard-egypt-247`)
- **Project ID:** `frozenguard-egypt-247` (**FrozenGuard Egypt**)
- **Android App Registered:** `eg.coldguard.cold_guard_egypt` (`1:281298037837:android:8685a8fff4c5f1178a0004`)
- **Web App Registered:** `1:281298037837:web:098b69e189fa680f8a0004`
- **Firebase Authentication:** Email/Password Sign-In, Registration, Password Reset, and Google Sign-In
- **Cloud Firestore (`frozenguard-db` in `me-central1`):** Per-user isolated security rules (`firestore.rules`) under `/users/{userId}`.
