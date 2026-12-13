import 'package:mqtt_client/mqtt_browser_client.dart';
import 'package:mqtt_client/mqtt_client.dart';

MqttClient createClient({
  required String broker,
  required int port,
  required String clientId,
}) {
  return MqttBrowserClient.withPort('ws://$broker/mqtt', clientId, 8000);
}
