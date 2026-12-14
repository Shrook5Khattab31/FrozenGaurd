import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'l10n/app_strings.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'services/auth_service.dart';
import 'services/clamp_alert_coordinator.dart';
import 'services/clamp_notification_service.dart';
import 'services/clamp_reading_source.dart';
import 'services/clamp_storage_service.dart';
import 'services/firestore_repository.dart';
import 'services/local_notification_service.dart';
import 'services/ml_alert_repository.dart';
import 'services/mqtt_service.dart';
import 'theme/frozenguard_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(
    FrozenGuardApp(
      clampAlertsFactory: (uid) => ClampAlertCoordinator(
        uid: uid,
        store: OfflineFirstClampStore(),
        notifier: SystemClampNotificationService(),
        source: MqttClampReadingSource(),
        push: FcmPushRegistrationService(),
      ),
    ),
  );
}

/// Simple StatefulWidget root managing EN/AR language toggle and Firebase Auth gate.
class FrozenGuardApp extends StatefulWidget {
  const FrozenGuardApp({
    super.key,
    this.auth,
    this.database,
    this.mqttClient,
    this.localNotifier,
    this.clampAlertsFactory,
    this.mlAlertRepository,
  });

  final AuthGateway? auth;
  final FrozenGuardDatabaseGateway? database;
  final FrozenGuardMqttClient? mqttClient;
  final LocalAlertNotifier? localNotifier;
  final ClampAlertCoordinator Function(String uid)? clampAlertsFactory;
  final MlAlertRepository? mlAlertRepository;

  @override
  State<FrozenGuardApp> createState() => _FrozenGuardAppState();
}

class _FrozenGuardAppState extends State<FrozenGuardApp> {
  AppLang _lang = AppLang.en;
  late final AuthGateway _auth;
  late final MlAlertRepository _mlAlerts;

  @override
  void initState() {
    super.initState();
    _auth = widget.auth ?? FirebaseAuthService();
    // One-line backend swap: replace this default with RemoteMlAlertRepository(...).
    _mlAlerts = widget.mlAlertRepository ?? MockMlAlertRepository();
  }

  void _toggleLanguage() {
    setState(() {
      _lang = _lang == AppLang.en ? AppLang.ar : AppLang.en;
    });
  }

  @override
  void dispose() {
    final repository = _mlAlerts;
    if (repository is MockMlAlertRepository) unawaited(repository.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FrozenGuard',
      debugShowCheckedModeBanner: false,
      theme: FrozenGuardTheme.light(),
      home: StreamBuilder<AppAuthUser?>(
        stream: _auth.authStateChanges,
        initialData: _auth.currentUser,
        builder: (context, snapshot) {
          final user = snapshot.data;
          if (user == null) {
            return AuthScreen(
              auth: _auth,
              lang: _lang,
              onToggleLanguage: _toggleLanguage,
            );
          }

          return HomeScreen(
            key: ValueKey<String>(user.uid),
            user: user,
            auth: _auth,
            database: widget.database,
            lang: _lang,
            onToggleLanguage: _toggleLanguage,
            mqttClient: widget.mqttClient,
            localNotifier: widget.localNotifier,
            clampAlertsFactory: widget.clampAlertsFactory,
            mlAlertRepository: _mlAlerts,
          );
        },
      ),
    );
  }
}
