# FrozenGuard — 24/7 Preventative Maintenance & Spoilage Prevention

A Material 3 Flutter mobile application helping cold-storage warehouse owners and technicians in Egypt prevent product spoilage and compressor burnout 24/7, backed by **Firebase Authentication** and **Cloud Firestore**.

## Firebase Backend (`frozenguard-egypt-247`)
- **Project ID:** `frozenguard-egypt-247` (**FrozenGuard Egypt**)
- **Android App Registered:** `eg.coldguard.cold_guard_egypt` (`1:281298037837:android:8685a8fff4c5f1178a0004`, configured in `android/app/google-services.json` with debug SHA-1/SHA-256 certificates)
- **Web App Registered:** `1:281298037837:web:098b69e189fa680f8a0004` (configured in `lib/firebase_options.dart`)
- **Firebase Authentication:** Email/Password Sign-In, Account Registration, Password Reset, and Google Sign-In (`google_sign_in ^7.2.0` on Android/iOS + `signInWithPopup` on Web)
- **Cloud Firestore (`frozenguard-db` in `me-central1`):** Enterprise Native Mode database with real-time updates and strict per-user Security Rules (`firestore.rules`) isolating `/users/{userId}` (`fridges`, `alerts`, and `maintenance_logs`).

## Core App Features
- **Per-Fridge 24/7 IoT Monitoring (`#FG-01`..`#FG-04`):** Live online/offline indicators (`Live • 24/7` vs `Offline`), green-to-red health bars, current temperatures, and plain-language badges.
- **Early-Alert Notification System:** Pinned Early Alert Banner, dismissible In-App Top Alert Popup with `"View"` action, OS local notifications (`flutter_local_notifications`), False-Alarm Suppression for open doors, and Bell Notification Center (`Early Alerts & History`).
- **2-Part Loss-Prevention Guidance:** Clear **Step 1 — Protect Stock** and **Step 2 — Fix Machine** steps + **"Mark Maintenance Done"** with Before vs. After saved stock & monthly EGP confirmation.
- **English / Egyptian-Friendly Arabic Toggle:** Instant `EN` / `عربي` switch across Auth, Home, Notification Center, and Fridge Details screens.

## Clamp monitoring rules (R1–R9)

Thresholds below are the defaults in `UnitClampConfig`; editable values are persisted per unit. R1–R6 require a learned baseline spanning at least 3 days. Vendor references are model-specific: BITZER operating instructions state 6–8 starts per hour and 5 minutes desired minimum operating time for the covered compressor family ([BITZER operating instructions](https://www.bitzer.de/shared_media/documentation/sb-510-3.pdf)); Copeland's 12 cycles/hour and 10-second recommendation is for reciprocating compressors in its system design guidance ([Copeland guide](https://webapps.copeland.com/online-product-information/Publication/LaunchPDF?Index=AEB&PDF=1362)). Confirm the correct model-specific manual before using either preset. The -18 °C storage reference comes from Codex/FAO guidance for quick-frozen foods ([FAO/WHO Codex](https://www.fao.org/fao-who-codexalimentarius/sh-proxy/en/?lnk=1&url=https%253A%252F%252Fworkspace.fao.org%252Fsites%252Fcodex%252FMeetings%252FCX-805-01%252Fal31_25e.pdf)). All other numerical limits are **indicative and unvalidated**; they are configuration only and need field validation before operational use.

| Rule | Implemented trigger threshold | Source / status |
| --- | --- | --- |
| R1 | Steady power at least 3% below baseline and duty or run time at least 10% above baseline | Indicative, unvalidated config; matched-ambient power comparison |
| R2 | Power at least 5% up and duty at least 10% up; room temperature stable when that sensor is enabled | Indicative, unvalidated config |
| R3 | Recent power step at least 8% or whole-feed fan step at least 91 W, with duty rise at least 8% | Indicative, unvalidated config (91 W = 65% of 140 W fan-step default) |
| R4 | At least 2 missed/truncated defrosts in 24 h plus duty rise at least 10% | Indicative, unvalidated config |
| R5 | At least 2 monotonic duty-creep days; duty rise at least 10%; power change between -3% and +5% | Indicative, unvalidated config |
| R6 | Run-time/pull-down degradation at least 12 percentage points above power change, without the R4 pattern | Indicative, unvalidated config |
| R7 | Zero current during demand for at least 35 min, or at least 3 rapid trips | 35 min is indicative config; -18 °C storage anchor is a sourced reference (FAO frozen-storage guidance). Trip-count threshold is indicative config. |
| R8 | BITZER preset: 8 starts/h warning, 15/h urgent ceiling, 3 min minimum run, 10 s minimum off. Copeland preset: 12 starts/h, 16/h urgent ceiling, 2 min minimum run, 10 s minimum off. | BITZER source gives 6–8 starts/h and 5 min desired minimum run for its covered family; Copeland source supports 12 cycles/h and 10 s minimum off for reciprocating compressors. App preset numbers 15/16 urgent ceilings and Copeland 2 min run are not vendor-sourced. |
| R9 | Sensor contradiction at least 15 min, flatline detection, or PF outside `(0.05, 1.0]` | Indicative, unvalidated config; informational only |

### Commit 6 UI and verification

Clamp onboarding, per-unit health dashboard cards, unit trend/detail view, alert detail, intervention log, and editable threshold settings are connected to the offline-first clamp coordinator. The dashboard exposes loading, empty, offline, stale, and retryable sync error presentations; shared clamp screens expose the same states. English and Arabic strings are centralized in `ClampStrings`, RTL is applied per screen, and interactive controls use 48 dp or larger targets where newly added. Accessibility semantics announce dashboard health and onboarding live status.

**Not implemented:** R1–R9 have deterministic evaluator logic; they are not claims of validated diagnosis. R1–R6 are baseline-gated. No equipment-specific limits are inferred where the configured sensors or compressor data are missing.

## Backend ML contract (placeholder)

`MlAlert` parses the backend's snake_case response (`machine_id`, `timestamp`, `predicted_part`, `predicted_code`, `part_score`, `code_score`, `fault_type`, `lead_h`, `sensor_note`, `stock_at_risk_egp`, `online`). Missing or malformed required values set `incompleteData`; the UI shows **Missing / Stale Data** and does not treat the record as Healthy or as a 100% score. Model scores are shown as “Model Score,” not probability.

`MlAlertRepository` defines `fetchUnits()`, `watchAlerts()`, `acknowledgeAlert()`, and `markMaintenanceDone()`. `MockMlAlertRepository` is the default, entirely local implementation. `RemoteMlAlertRepository` delegates to an injected REST/MQTT transport; swap the default repository in `FrozenGuardAppState.initState` when that transport is ready. Demo chips emit `NORMAL`, `COND_DIRT`, `COMP_DEGRAD`, `COMP_WEAR`, `FAN_DEGRAD`, and `DEFROST_FAIL` outputs. The app retains a fourth frozen backup room for existing data/test compatibility; the first three demo units use the requested strawberries, peas/corn, and mango names with machine IDs `test_01`–`test_03`.
