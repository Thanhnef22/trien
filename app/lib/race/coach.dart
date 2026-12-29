import 'dart:async';

import '../app/options.dart';
import '../app/voice.dart';
import '../track/track_accumulator.dart';
import '../track/track_point.dart';
import 'course.dart';
import 'race_store.dart';

/// Cuộc đua đang diễn ra, hoặc vừa về đích.
class LiveRace {
  const LiveRace({
    required this.name,
    required this.elapsed,
    required this.record,
    required this.behind,
    required this.leftM,
  });

  final String name;
  final Duration elapsed;
  final Duration record;

  /// Chậm hơn kỷ lục bao nhiêu ở cùng chỗ; âm là nhanh hơn.
  final Duration behind;
  final double leftM;

  bool get finished => leftM == 0;
}

/// Đi cùng người chạy trong một buổi tập: đua với kỷ lục và đọc mỗi km.
class Coach {
  Coach(this._options, {this._races, this._voice = const Voice()});

  static const _showResultFor = Duration(minutes: 1);

  final Options _options;
  final RaceStore? _races;
  final Voice _voice;

  /// Trống khi các đoạn đường chưa đọc xong từ database.
  List<_Runner>? _runners;
  final _waiting = <TrackPoint>[];
  int _session = 0;

  DateTime? _now;
  _Runner? _shown;
  ({LiveRace race, DateTime until})? _result;
  KeptPoint? _last;
  int _kmStartMs = 0;

  /// Trống khi không ở trên đoạn nào.
  LiveRace? get race {
    if (_shown case final runner?) return runner.live(_now!);
    final result = _result;
    return result != null && _now!.isBefore(result.until) ? result.race : null;
  }

  void begin(Sport sport) {
    end();
    final races = _races;
    if (races == null || !_options[Option.race]) {
      _runners = const [];
    } else {
      unawaited(_load(races, sport, _session));
    }
  }

  Future<void> _load(RaceStore races, Sport sport, int session) async {
    var loaded = const <Race>[];
    try {
      loaded = await races.load(sport);
    } on Object {
      // Không đọc được thì vẫn ghi buổi tập, chỉ không đua.
    }
    if (session != _session) return;
    _runners = [for (final race in loaded) _Runner(race)];
    for (final point in _waiting) {
      _follow(point, aloud: false);
    }
    _waiting.clear();
  }

  void end() {
    _session++;
    _runners = null;
    _waiting.clear();
    _shown = null;
    _result = null;
    _last = null;
    _kmStartMs = 0;
  }

  /// [kept] là điểm được giữ gần nhất, có quãng đường và giờ tập. Tắt [aloud]
  /// khi dựng lại buổi dang dở.
  void add(TrackPoint point, KeptPoint kept, {bool aloud = true}) {
    _countKm(kept, aloud: aloud);
    if (_runners == null) {
      _waiting.add(point);
    } else {
      _follow(point, aloud: aloud);
    }
  }

  void _follow(TrackPoint point, {required bool aloud}) {
    _now = point.time;
    for (final runner in _runners!) {
      final wasShown = identical(runner, _shown);
      final event = runner.tracker.add(point);
      if (event == RaceEvent.started) runner.halfDone = false;
      if (!wasShown) continue;
      switch (event) {
        case RaceEvent.finished:
          final race = runner.result();
          _result = (race: race, until: point.time.add(_showResultFor));
          _say(
            'Về đích. ${spokenDuration(race.elapsed)}. ${_compare(race)}.',
            Option.raceVoice,
            aloud: aloud,
          );
        case RaceEvent.lost:
          _say('Đã rời đoạn đường, thôi đua.', Option.raceVoice, aloud: aloud);
        case RaceEvent.started:
        case null:
          break;
      }
    }
    final old = _shown;
    // Hai đoạn chồng nhau thì theo đoạn bắt đầu trước.
    final racing = _runners!.where((runner) => runner.tracker.racing).toList()
      ..sort((a, b) => a.tracker.startedAt!.compareTo(b.tracker.startedAt!));
    final shown = _shown = racing.firstOrNull;
    if (shown == null) return;
    if (!identical(shown, old)) {
      _result = null;
      _say(
        'Bắt đầu đua ${shown.race.name}. '
        'Kỷ lục ${spokenDuration(shown.race.ghost.elapsed)}.',
        Option.raceVoice,
        aloud: aloud,
      );
    }
    if (!shown.halfDone &&
        shown.tracker.doneM >= shown.race.course.lengthM / 2) {
      shown.halfDone = true;
      _say(
        'Nửa đoạn. ${_compare(shown.live(point.time))}.',
        Option.raceVoice,
        aloud: aloud,
      );
    }
  }

  void _countKm(KeptPoint kept, {required bool aloud}) {
    final last = _last;
    _last = kept;
    if (last == null) return;
    final km = kept.distanceM ~/ 1000;
    if (km == last.distanceM ~/ 1000) return;
    final ratio =
        (km * 1000 - last.distanceM) / (kept.distanceM - last.distanceM);
    final atMs =
        last.movingMs + ((kept.movingMs - last.movingMs) * ratio).round();
    final taken = Duration(milliseconds: atMs - _kmStartMs);
    _kmStartMs = atMs;
    // Trên đoạn đang đua thì chỉ nghe chuyện đua.
    if (_shown != null) return;
    _say(
      '$km ki lô mét. Ki lô mét vừa rồi ${spokenDuration(taken)}.',
      Option.kmVoice,
      aloud: aloud,
    );
  }

  void _say(String text, Option option, {required bool aloud}) {
    if (aloud && _options[option]) unawaited(_voice.speak(text));
  }
}

class _Runner {
  _Runner(this.race) : tracker = RaceTracker(race.course);

  final Race race;
  final RaceTracker tracker;
  bool halfDone = false;

  LiveRace live(DateTime now) {
    final elapsed = now.difference(tracker.startedAt!);
    return LiveRace(
      name: race.name,
      elapsed: elapsed,
      record: race.ghost.elapsed,
      behind: elapsed - race.ghost.at(tracker.doneM),
      // Chưa chốt giờ thì chưa phải về đích.
      leftM: (race.course.lengthM - tracker.doneM).clamp(1, double.infinity),
    );
  }

  LiveRace result() {
    final elapsed = tracker.finished!.elapsed;
    return LiveRace(
      name: race.name,
      elapsed: elapsed,
      record: race.ghost.elapsed,
      behind: elapsed - race.ghost.elapsed,
      leftM: 0,
    );
  }
}

String _compare(LiveRace race) {
  final seconds = roundedSeconds(race.behind);
  if (seconds == 0) return 'Bằng kỷ lục';
  final gap = spokenDuration(Duration(seconds: seconds.abs()));
  return seconds < 0 ? 'Nhanh hơn kỷ lục $gap' : 'Chậm hơn kỷ lục $gap';
}

int roundedSeconds(Duration duration) =>
    (duration.inMilliseconds / 1000).round();

/// 1 giờ 2 phút 5 giây.
String spokenDuration(Duration duration) {
  final total = roundedSeconds(duration);
  final (hours, minutes, seconds) = (
    total ~/ 3600,
    total ~/ 60 % 60,
    total % 60,
  );
  return [
    if (hours > 0) '$hours giờ',
    if (minutes > 0) '$minutes phút',
    if (seconds > 0 || total == 0) '$seconds giây',
  ].join(' ');
}
