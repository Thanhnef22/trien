import 'package:flutter/services.dart';

/// Giọng đọc tiếng Việt có sẵn của máy.
class Voice {
  const Voice();

  static const _channel = MethodChannel('trien/voice');

  /// `false` khi máy chưa cài giọng tiếng Việt.
  Future<bool> available() async {
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } on Object {
      return false;
    }
  }

  /// Không đọc được thì thôi: chữ trên màn hình vẫn đủ.
  Future<void> speak(String text) async {
    try {
      await _channel.invokeMethod<void>('speak', text);
    } on Object {
      return;
    }
  }
}
