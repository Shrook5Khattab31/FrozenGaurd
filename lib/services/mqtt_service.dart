import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:mqtt_client/mqtt_client.dart';

import '../models/cold_room.dart';
import 'mqtt_factory.dart';

enum MqttStatus { disconnected, connecting, connected, offline }

abstract class FrozenGuardMqttClient {
  Future<void> connect({
    required ValueChanged<ColdRoomPrediction> onPrediction,
    required ValueChanged<MqttStatus> onStatusChanged,
  });

  Future<void> disconnect();
}

/// Subscribes to external Python ML JSON predictions over MQTT:
/// broker.hivemq.com, port 1883, topic `warehouse/+/status`.
class HiveMqService implements FrozenGuardMqttClient {
  HiveMqService({
    this.broker = 'broker.hivemq.com',
    this.port = 1883,
    this.topic = 'warehouse/+/status',
  });

  final String broker;
  final int port;
  final String topic;

  MqttClient? _client;
  StreamSubscription<List<MqttReceivedMessage<MqttMessage>>>? _sub;
  bool _manualDisconnect = false;

  @override
  Future<void> connect({
    required ValueChanged<ColdRoomPrediction> onPrediction,
    required ValueChanged<MqttStatus> onStatusChanged,
  }) async {
    await disconnect();
    _manualDisconnect = false;
    onStatusChanged(MqttStatus.connecting);

    final id = 'frozenguard_${Random().nextInt(899999) + 100000}';
    final client = buildPlatformMqttClient(
      broker: broker,
      port: port,
      clientId: id,
    );

    client.logging(on: false);
    client.keepAlivePeriod = 30;
    client.connectTimeoutPeriod = 7000;
    client.autoReconnect = true;
    client.resubscribeOnAutoReconnect = true;

    client.onConnected = () => onStatusChanged(MqttStatus.connected);
    client.onAutoReconnect = () {
      if (!_manualDisconnect) onStatusChanged(MqttStatus.connecting);
    };
    client.onAutoReconnected = () => onStatusChanged(MqttStatus.connected);
    client.onDisconnected = () {
      onStatusChanged(
        _manualDisconnect ? MqttStatus.disconnected : MqttStatus.offline,
      );
    };

    client.connectionMessage = MqttConnectMessage()
        .withClientIdentifier(id)
        .startClean()
        .withWillQos(MqttQos.atLeastOnce);

    _client = client;

    try {
      final result = await client.connect();
      if (result?.state == MqttConnectionState.connected) {
        onStatusChanged(MqttStatus.connected);
        client.subscribe(topic, MqttQos.atLeastOnce);
        _sub = client.updates?.listen((messages) {
          for (final item in messages) {
            final msg = item.payload;
            if (msg is! MqttPublishMessage) continue;
            final payload = MqttPublishPayload.bytesToStringAsString(
              msg.payload.message,
            );
            try {
              onPrediction(ColdRoomPrediction.fromJsonString(payload));
            } catch (e) {
              debugPrint('Ignored invalid MQTT JSON: $e');
            }
          }
        });
      } else {
        await _closeSocket();
        onStatusChanged(MqttStatus.offline);
      }
    } catch (e) {
      debugPrint('MQTT connect failed: $e');
      await _closeSocket();
      onStatusChanged(MqttStatus.offline);
    }
  }

  Future<void> _closeSocket() async {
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
    await _closeSocket();
  }
}
