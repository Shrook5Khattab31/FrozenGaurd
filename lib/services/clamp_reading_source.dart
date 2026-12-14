import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:mqtt_client/mqtt_client.dart';

import '../models/clamp_models.dart';
import 'mqtt_factory.dart';

class IncomingClampPacket {
  const IncomingClampPacket({
    required this.unitId,
    required this.sample,
  });

  final String unitId;
  final ClampSample sample;
}

enum ClampLinkState { disconnected, connecting, live, offline }

abstract class ClampReadingSource {
  Future<void> connect({
    required ValueChanged<IncomingClampPacket> onPacket,
    required ValueChanged<ClampLinkState> onStateChanged,
  });
  Future<void> disconnect();
}

/// Subscribes to live MQTT clamp readings on `warehouse/+/clamp`
/// (`broker.hivemq.com:1883`) behind [ClampReadingSource].
class MqttClampReadingSource implements ClampReadingSource {
  MqttClampReadingSource({
    this.broker = 'broker.hivemq.com',
    this.port = 1883,
    this.topic = 'warehouse/+/clamp',
  });

  final String broker;
  final int port;
  final String topic;

  MqttClient? _client;
  StreamSubscription<List<MqttReceivedMessage<MqttMessage>>>? _sub;
  bool _manualDisconnect = false;

  @override
  Future<void> connect({
    required ValueChanged<IncomingClampPacket> onPacket,
    required ValueChanged<ClampLinkState> onStateChanged,
  }) async {
    await disconnect();
    _manualDisconnect = false;
    onStateChanged(ClampLinkState.connecting);

    final clientId = 'fg_clamp_${Random().nextInt(899999) + 100000}';
    final client = buildPlatformMqttClient(
      broker: broker,
      port: port,
      clientId: clientId,
    );

    client.logging(on: false);
    client.keepAlivePeriod = 30;
    client.connectTimeoutPeriod = 7000;
    client.autoReconnect = true;
    client.resubscribeOnAutoReconnect = true;

    client.onConnected = () => onStateChanged(ClampLinkState.live);
    client.onAutoReconnect = () {
      if (!_manualDisconnect) onStateChanged(ClampLinkState.connecting);
    };
    client.onAutoReconnected = () => onStateChanged(ClampLinkState.live);
    client.onDisconnected = () {
      onStateChanged(
        _manualDisconnect ? ClampLinkState.disconnected : ClampLinkState.offline,
      );
    };

    client.connectionMessage = MqttConnectMessage()
        .withClientIdentifier(clientId)
        .startClean()
        .withWillQos(MqttQos.atLeastOnce);

    _client = client;

    try {
      final status = await client.connect();
      if (status?.state == MqttConnectionState.connected) {
        onStateChanged(ClampLinkState.live);
        client.subscribe(topic, MqttQos.atLeastOnce);
        _sub = client.updates?.listen((messages) {
          for (final envelope in messages) {
            final msg = envelope.payload;
            if (msg is! MqttPublishMessage) continue;
            final payload = MqttPublishPayload.bytesToStringAsString(
              msg.payload.message,
            );
            try {
              final map = Map<String, dynamic>.from(
                jsonDecode(payload) as Map,
              );
              final topicParts = envelope.topic.split('/');
              final fallbackUnit =
                  topicParts.length >= 2 ? topicParts[1] : 'store_01';
              final unitId = (map['unit_id'] as String?)?.trim() ?? fallbackUnit;
              onPacket(
                IncomingClampPacket(
                  unitId: unitId,
                  sample: ClampSample.fromJson(map),
                ),
              );
            } catch (e) {
              debugPrint('Ignored malformed clamp JSON: $e');
            }
          }
        });
      } else {
        await _close();
        onStateChanged(ClampLinkState.offline);
      }
    } catch (e) {
      debugPrint('Clamp MQTT offline: $e');
      await _close();
      onStateChanged(ClampLinkState.offline);
    }
  }

  Future<void> _close() async {
    await _sub?.cancel();
    _sub = null;
    final c = _client;
    _client = null;
    if (c != null) {
      try {
        c.autoReconnect = false;
        c.disconnect();
      } catch (_) {}
    }
  }

  @override
  Future<void> disconnect() async {
    _manualDisconnect = true;
    await _close();
  }
}

abstract class PushRegistrationGateway {
  Future<String?> registerDeviceToken();
}

/// Registers FCM client token for high-priority server-side urgent push wakeups
/// when the mobile OS terminates the app.
class FcmPushRegistrationService implements PushRegistrationGateway {
  @override
  Future<String?> registerDeviceToken() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return null;
    }
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        criticalAlert: true,
      );
      // The replacement register()/onRegistered API returns an installation ID,
      // while this gateway must persist the actual FCM delivery token.
      // ignore: deprecated_member_use
      return await messaging.getToken();
    } catch (e) {
      debugPrint('FCM token registration skipped: $e');
      return null;
    }
  }
}
