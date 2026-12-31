import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/models.dart';
import '../data/settings_store.dart';

class CloudService {
  static const String defaultBaseUrl =
      'https://smart-guardian-dashboard.vercel.app';
  static const String setupCode = '5856a73ef4e8e0aada';

  final SettingsStore settings;

  CloudService(this.settings);

  DateTime? _lastUpload;
  String? _lastLevel;
  String? lastError;

  String get baseUrl {
    final custom = settings.cloudUrl.trim();
    return custom.isEmpty ? defaultBaseUrl : custom;
  }

  bool get linked => settings.cloudEnabled && settings.cloudDeviceKey.isNotEmpty;

  String get placeName => settings.placeName;

  Future<bool> register(String place) async {
    final name = place.trim();
    if (name.isEmpty) {
      lastError = 'Enter a name for this place first.';
      return false;
    }
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/register'),
            headers: {
              'content-type': 'application/json',
              'x-setup-code': setupCode,
            },
            body: jsonEncode({'place': name}),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        lastError = 'The dashboard refused the registration (${response.statusCode}).';
        return false;
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      await settings.setPlaceName(name);
      await settings.setCloudDevice(
        (data['id'] ?? '').toString(),
        (data['key'] ?? '').toString(),
      );
      final topic = (data['topic'] ?? '').toString();
      if (topic.isNotEmpty) await settings.setAlertTopic(topic);
      await settings.setCloudEnabled(true);
      lastError = null;
      return true;
    } catch (error) {
      lastError = 'Could not reach the dashboard. Check the internet connection.';
      return false;
    }
  }

  Future<bool> ping() async {
    try {
      final response = await http
          .get(Uri.parse(baseUrl))
          .timeout(const Duration(seconds: 15));
      return response.statusCode < 500;
    } catch (_) {
      return false;
    }
  }

  Future<void> upload(SensorReading reading, {bool force = false}) async {
    if (!linked) return;
    final now = DateTime.now();
    final levelChanged = _lastLevel != null && _lastLevel != reading.riskLevel;
    if (!force &&
        _lastUpload != null &&
        now.difference(_lastUpload!) < const Duration(seconds: 10) &&
        !levelChanged) {
      return;
    }
    _lastUpload = now;
    _lastLevel = reading.riskLevel;
    final body = jsonEncode({
      'ts': reading.timestamp.toUtc().toIso8601String(),
      'temperature': reading.temperature,
      'humidity': reading.humidity,
      'smoke': reading.smoke,
      'gas': reading.gas,
      'flame': reading.flameDetected,
      'source': reading.source.name,
    });
    try {
      await http
          .post(
            Uri.parse('$baseUrl/api/ingest'),
            headers: {
              'content-type': 'application/json',
              'x-device-key': settings.cloudDeviceKey,
            },
            body: body,
          )
          .timeout(const Duration(seconds: 15));
      lastError = null;
    } catch (_) {
      lastError = 'Reading not sent to the dashboard.';
    }
  }
}
