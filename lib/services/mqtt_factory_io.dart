import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

MqttClient createClient({
  required String broker,
  required int port,
  required String clientId,
}) {
  final client = MqttServerClient.withPort(broker, clientId, port);
  client.secure = false;
  return client;
}
