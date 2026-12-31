import 'package:flutter/services.dart';

class AlertService {
  static const _channel = MethodChannel('smart_guardian/alerts');

  Future<bool> start(String topic) async {
    if (topic.trim().isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>('start', {'topic': topic}) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod('stop');
    } on PlatformException {
      // Nothing to stop.
    } on MissingPluginException {
      // Not running on Android.
    }
  }

  Future<bool> isRunning() async {
    try {
      return await _channel.invokeMethod<bool>('isRunning') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
