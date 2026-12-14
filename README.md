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
