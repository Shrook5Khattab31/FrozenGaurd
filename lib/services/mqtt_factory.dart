import 'package:mqtt_client/mqtt_client.dart';

import 'mqtt_factory_io.dart'
    if (dart.library.js_interop) 'mqtt_factory_web.dart' as impl;

MqttClient buildPlatformMqttClient({
  required String broker,
  required int port,
  required String clientId,
}) {
  return impl.createClient(broker: broker, port: port, clientId: clientId);
}
