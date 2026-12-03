import 'package:kbo_engine/kbo_engine.dart';

import '../data/app_data.dart';

/// 선발 요원: 시즌 선발 등판이 5경기 이상인 투수. 불펜 운용 후보에서 뺀다.
bool isStartingPitcher(PlayerCard p) => p.pitcherStarts >= 5;

/// 불펜에서 맡는 역할.
enum BullpenRole {
  /// 필승조: 7회 이후 접전(동점~3점 앞섬, 1점 뒤짐)에 1이닝씩.
  setup('필승조'),

  /// 추격조·롱릴리프: 선발이 일찍 내려가거나 점수 차가 클 때 길게(최대 3이닝).
  long('추격조'),

  /// 마무리: 9회 이후 1~3점 앞설 때.
  closer('마무리');

  const BullpenRole(this.label);
  final String label;
}

/// 경기 전에 정한 한 팀의 불펜 운용: 역할마다 나올 투수를 몇 명씩 정해 둔다.
/// 교체 시점에 경기 상황(이닝·점수 차)에 맞는 역할에서, 아직 안 나온 투수를 정한 순서대로 올린다.
/// 그래서 접전이면 필승조·마무리, 크게 앞서거나 뒤지면 추격조만 나오는 식으로 일부만 등판한다.
class BullpenPlan {
  BullpenPlan({List<String> setup = const [], List<String> long = const [], String? closer})
      : slots = List.unmodifiable([
          for (var i = 0; i < setupSize; i++) i < setup.length ? setup[i] : null,
          for (var i = 0; i < longSize; i++) i < long.length ? long[i] : null,
          closer,
        ]);

  BullpenPlan._(List<String?> slots) : slots = List.unmodifiable(slots);

  static const setupSize = 3;
  static const longSize = 3;
  static const slotCount = setupSize + longSize + 1;

  /// 칸: 필승조 [setupSize]칸, 추격조 [longSize]칸, 마무리 1칸. 빈 칸은 null.
  final List<String?> slots;

  List<String> get setup => slots.take(setupSize).whereType<String>().toList();
  List<String> get long => slots.skip(setupSize).take(longSize).whereType<String>().toList();
  String? get closer => slots.last;

  /// 계획에 든 모든 투수.
  Iterable<String> get all => slots.whereType<String>();

  static BullpenRole roleOfSlot(int index) => index < setupSize
      ? BullpenRole.setup
      : index < setupSize + longSize
          ? BullpenRole.long
          : BullpenRole.closer;

  /// 칸 이름: "필승조 1", "추격조 2", "마무리".
  static String slotLabel(int index) {
    final role = roleOfSlot(index);
    return switch (role) {
      BullpenRole.setup => '${role.label} ${index + 1}',
      BullpenRole.long => '${role.label} ${index - setupSize + 1}',
      BullpenRole.closer => role.label,
    };
  }

  /// [playerId]가 맡은 역할. 계획에 없으면 null.
  BullpenRole? roleOf(String playerId) {
    final i = slots.indexOf(playerId);
    return i < 0 ? null : roleOfSlot(i);
  }

  /// 시즌 기록으로 짠 기본 운용 (선발 요원 제외):
  /// 세이브가 가장 많은 구원이 마무리, 홀드가 많은 순 [setupSize]명이 필승조,
  /// 남은 구원 중 구원 이닝이 많은 순 [longSize]명이 추격조.
  factory BullpenPlan.suggested(AppData data, String teamId, String starterId) {
    final relievers = [
      for (final id in GameEngine.starterCandidates(data.season, teamId))
        if (id != starterId && !isStartingPitcher(data.player(id))) id,
    ];
    String? closer;
    var bestSaves = 0;
    for (final id in relievers) {
      final s = data.player(id).saves ?? 0;
      if (s > bestSaves) {
        bestSaves = s;
        closer = id;
      }
    }
    int outs(String id) => data.player(id).outsPitched ?? 0;
    final rest = [for (final id in relievers) if (id != closer) id];
    final setup = [...rest]..sort((a, b) {
        final c = (data.player(b).holds ?? 0).compareTo(data.player(a).holds ?? 0);
        return c != 0 ? c : outs(b).compareTo(outs(a));
      });
    final chosenSetup = setup.take(setupSize).toList();
    final long = [for (final id in rest) if (!chosenSetup.contains(id)) id]..sort((a, b) => outs(b).compareTo(outs(a)));
    return BullpenPlan(setup: chosenSetup, long: long.take(longSize).toList(), closer: closer);
  }

  /// 선발이 바뀌어 그 투수가 계획에 있으면 뺀다.
  BullpenPlan without(String playerId) => BullpenPlan._([for (final id in slots) id == playerId ? null : id]);

  /// [index]번 칸을 [playerId]로 바꾼다. 이미 다른 칸에 있으면 두 칸을 맞바꾼다.
  BullpenPlan withSlot(int index, String playerId) {
    final next = List.of(slots);
    final at = next.indexOf(playerId);
    if (at >= 0) next[at] = next[index];
    next[index] = playerId;
    return BullpenPlan._(next);
  }

  bool sameAs(BullpenPlan other) => [for (var i = 0; i < slotCount; i++) slots[i] == other.slots[i]].every((x) => x);

  Map<String, dynamic> toJson() => {'setup': setup, 'long': long, 'closer': closer};

  /// 저장 파일에서 읽는다. 이전 형식(계투 순서 'order')은 앞 3명을 필승조, 나머지를 추격조로 옮긴다.
  /// 모양이 다르면 null (그 팀은 기록 기반 기본 운용).
  static BullpenPlan? fromJson(Object? json) {
    if (json is! Map) return null;
    bool strings(Object? v) => v is List && v.every((e) => e is String);
    final closer = json['closer'];
    if (closer != null && closer is! String) return null;
    if (json.containsKey('order')) {
      final order = json['order'];
      if (!strings(order)) return null;
      final list = (order as List).cast<String>();
      return BullpenPlan(setup: list.take(setupSize).toList(), long: list.skip(setupSize).toList(), closer: closer as String?);
    }
    final setup = json['setup'], long = json['long'];
    if (!strings(setup) || !strings(long)) return null;
    return BullpenPlan(setup: (setup as List).cast<String>(), long: (long as List).cast<String>(), closer: closer as String?);
  }
}

/// 시드·팀·용도로 정해지는 0~1 값. 같은 경기면 늘 같은 값이라 이어하기에서도 판단이 같다.
double _roll(int seed, String teamId, int salt) {
  var h = seed * 0x9E3779B1 + salt * 0x85EBCA77;
  for (final c in teamId.codeUnits) {
    h = (h ^ c) * 0x01000193;
    h &= 0x7FFFFFFF;
  }
  h ^= h >> 15;
  h = (h * 0x2C1B3C6D) & 0x7FFFFFFF;
  h ^= h >> 12;
  return (h & 0xFFFF) / 0x10000;
}

/// 투수 교체를 정한다. 다음 타석 직전(과 타석 직후)에 부른다. 교체 시점이 아니면 아무것도 하지 않는다.
///
/// 선발:
/// - 조기 강판: 6실점, 한 이닝 4실점, 또는 5실점 이상에서 그 이닝 2실점이면 이닝 중이라도 내린다.
/// - 이닝 시작마다 실점·상대한 타자 수로 계속 던질지 정한다. 잘 던질수록 길게 간다
///   (4실점↑ 5이닝, 3실점 7이닝, 2실점 8이닝, 1실점 이하면 9회까지). 타자 수 한도는 경기마다 조금씩 다르다.
/// - 8이닝을 1실점 이하로 막으면 확률로 9회에 올라 완투·완봉을 노린다. 9회에 실점하고 세이브 상황이면 마무리로 바꾼다.
///
/// 구원: 필승조·마무리는 1이닝, 추격조는 최대 3이닝을 맡는다. 한 이닝 3실점이면 이닝 중에도 바꾼다.
///
/// 누가 올라갈지는 [plan](없으면 시즌 기록으로 짠 기본 운용)의 역할과 경기 상황으로 정한다:
/// - 9회 이후 1~3점 앞섬 → 마무리 → 필승조 → 추격조
/// - 7회 이후 접전(1점 뒤짐~3점 앞섬) → 필승조 → (9회 이후 동점·리드면 마무리) → 추격조
/// - 그 밖(이른 이닝, 큰 점수 차) → 추격조 → 필승조
/// 각 역할에서는 아직 안 나온 투수를 정한 순서대로 쓰고, 계획을 다 쓰면 남은 구원 → 마무리 → 선발 요원 순.
///
/// 교체는 엔진의 교체 기록에 남으므로 이어하기·재현에서도 같은 시점에 같은 교체가 일어난다.
/// 반환값: 교체했으면 새 투수 ID.
String? autoPitchingChange(GameEngine engine, AppData data, String teamId, {BullpenPlan? plan}) {
  final s = engine.state;
  if (s.isFinished || !engine.canSubstitutePitcher(teamId)) return null;
  final defenseId = s.isTop ? engine.homeTeamId : engine.awayTeamId;
  if (defenseId != teamId) return null;

  final bullpen = plan ?? BullpenPlan.suggested(data, teamId, engine.startingPitcherFor(teamId));
  final current = engine.pitcherFor(teamId);
  final mine = engine.logs.where((l) => l.pitcherId == current).toList();
  var outs = 0, runs = 0, runsThisHalf = 0;
  for (final l in mine) {
    outs += l.transition.outsAfterPlay - l.before.outs;
    runs += l.transition.scored.length;
    if (l.inning == s.inning && l.isTop == s.isTop) runsThisHalf += l.transition.scored.length;
  }
  final batters = mine.length;
  final starter = current == engine.startingPitcherFor(teamId);
  final halfStart = s.outs == 0 && s.bases.every((b) => b == null) &&
      (engine.logs.isEmpty || engine.logs.last.inning != s.inning || engine.logs.last.isTop != s.isTop);
  final lead = teamId == engine.homeTeamId ? s.homeScore - s.awayScore : s.awayScore - s.homeScore;
  final saveSituation = s.inning >= 9 && lead >= 1 && lead <= 3;
  final closeLate = s.inning >= 7 && lead >= -1 && lead <= 3;
  final candidates = engine.pitcherCandidates(teamId);
  final closerReady = bullpen.closer != null && candidates.contains(bullpen.closer);

  bool change;
  if (starter) {
    final knockout = runs >= 6 || runsThisHalf >= 4 || (runs >= 5 && runsThisHalf >= 2);
    // 상대한 타자 수 한도: 경기마다 28~35명.
    final batterLimit = 28 + (_roll(engine.seed, teamId, 1) * 8).floor();
    if (knockout || batters >= batterLimit + 4) {
      change = true;
    } else if (halfStart) {
      final outsLimit = runs >= 4 ? 15 : runs == 3 ? 21 : runs == 2 ? 24 : 27;
      change = outs >= outsLimit || batters >= batterLimit;
      if (!change && outs >= 24) {
        // 9회: 완투·완봉 도전. 무실점이면 40%, 1실점이면 15%.
        change = _roll(engine.seed, teamId, 2) >= (runs == 0 ? 0.4 : 0.15);
      }
    } else {
      // 완투 도전 중 9회에 실점하고 세이브 상황이면 마무리.
      change = outs >= 24 && runsThisHalf >= 1 && saveSituation && closerReady;
    }
  } else {
    final role = bullpen.roleOf(current) ?? BullpenRole.setup;
    final pitchedEarlierHalf = mine.any((l) => l.inning != s.inning || l.isTop != s.isTop);
    if (runsThisHalf >= 3) {
      change = true;
    } else if (!halfStart || !pitchedEarlierHalf) {
      change = false;
    } else if (role == BullpenRole.long) {
      // 추격조는 3이닝(또는 3실점)까지. 7회 이후 접전이 되면 필승조에게 넘긴다.
      change = outs >= 9 || runs >= 3 || closeLate;
    } else {
      change = true;
    }
  }
  if (!change || candidates.isEmpty) return null;

  String? firstReady(Iterable<String> ids) => ids.where(candidates.contains).firstOrNull;
  final groups = <Iterable<String>>[
    if (saveSituation) ...[
      [?bullpen.closer], bullpen.setup, bullpen.long,
    ] else if (closeLate) ...[
      bullpen.setup, if (s.inning >= 9 && lead >= 0) [?bullpen.closer], bullpen.long,
    ] else ...[
      bullpen.long, bullpen.setup,
    ],
  ];
  String? chosen;
  for (final g in groups) {
    chosen = firstReady(g);
    if (chosen != null) break;
  }
  if (chosen == null) {
    // 계획을 다 썼다: 계획 밖 구원(구원 이닝 많은 순) → 마무리 → 선발 요원.
    int outsOf(String id) => data.player(id).outsPitched ?? 0;
    final unplanned = [
      for (final id in candidates)
        if (!bullpen.all.contains(id) && !isStartingPitcher(data.player(id))) id,
    ]..sort((a, b) => outsOf(b).compareTo(outsOf(a)));
    final rest = [...candidates]..sort((a, b) => outsOf(b).compareTo(outsOf(a)));
    chosen = unplanned.firstOrNull ?? (closerReady ? bullpen.closer : null) ?? rest.first;
  }
  engine.substitutePitcher(teamId, chosen);
  return chosen;
}
