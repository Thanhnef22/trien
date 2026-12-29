import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Những thứ bật tắt được trong Cài đặt.
enum Option {
  race(byDefault: true),
  raceVoice(byDefault: true),
  kmVoice(byDefault: true),

  /// Tắt sẵn: tải bản đồ là cho máy chủ khác biết khu vực đang xem.
  map(byDefault: false),
  terrain(byDefault: false);

  const Option({required this.byDefault});

  final bool byDefault;
}

class Options extends ChangeNotifier {
  Options(this._preferences);

  final SharedPreferences _preferences;

  bool operator [](Option option) =>
      _preferences.getBool(_key(option)) ?? option.byDefault;

  Future<void> set(Option option, {required bool on}) async {
    final saved = _preferences.setBool(_key(option), on);
    notifyListeners();
    await saved;
  }

  static String _key(Option option) => 'option_${option.name}';
}
