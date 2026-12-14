import 'package:flutter/material.dart';

import 'l10n/app_strings.dart';
import 'screens/home_screen.dart';
import 'services/local_notification_service.dart';
import 'services/mqtt_service.dart';
import 'theme/frozenguard_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FrozenGuardApp());
}

/// Simple StatefulWidget root managing EN/AR language toggle and app theme.
class FrozenGuardApp extends StatefulWidget {
  const FrozenGuardApp({
    super.key,
    this.mqttClient,
    this.localNotifier,
  });

  final FrozenGuardMqttClient? mqttClient;
  final LocalAlertNotifier? localNotifier;

  @override
  State<FrozenGuardApp> createState() => _FrozenGuardAppState();
}

class _FrozenGuardAppState extends State<FrozenGuardApp> {
  AppLang _lang = AppLang.en;

  void _toggleLanguage() {
    setState(() {
      _lang = _lang == AppLang.en ? AppLang.ar : AppLang.en;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FrozenGuard',
      debugShowCheckedModeBanner: false,
      theme: FrozenGuardTheme.light(),
      home: HomeScreen(
        lang: _lang,
        onToggleLanguage: _toggleLanguage,
        mqttClient: widget.mqttClient,
        localNotifier: widget.localNotifier,
      ),
    );
  }
}
