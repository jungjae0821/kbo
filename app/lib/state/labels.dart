import 'package:kbo_engine/kbo_engine.dart';

String outcomeLabel(PlateOutcome o) => switch (o) {
      PlateOutcome.strikeout => '삼진',
      PlateOutcome.walk => '볼넷',
      PlateOutcome.hitByPitch => '몸에 맞는 공',
      PlateOutcome.single => '단타',
      PlateOutcome.doubleHit => '2루타',
      PlateOutcome.triple => '3루타',
      PlateOutcome.homeRun => '홈런',
      PlateOutcome.otherOut => '아웃',
    };

/// 타석 결과 이름. 병살·희생플라이·진루타처럼 아웃 중에 생긴 상황은 그 이름으로 보여 준다.
/// 끝내기 타석은 앞에 '끝내기'를 붙이고, 안타는 [creditedOutcome]대로 인정한 루타로 적는다.
String playLabel(PlateAppearanceLog log) {
  final name = switch (log.transition.note) {
    PlayNote.doublePlay => '병살타',
    PlayNote.runScoredOnOut => '희생플라이',
    PlayNote.runnerAdvancedOnOut => '진루타',
    null => outcomeLabel(creditedOutcome(log)),
  };
  return log.after.end == GameEnd.walkOff ? '끝내기 $name' : name;
}

/// 기록상 인정하는 타석 결과.
///
/// 야구 규칙 9.06(f): 9회말 이후 홈팀의 결승 득점이 나오면 경기가 그 순간 끝나므로,
/// 장외 홈런이 아닌 안타는 결승 주자가 나아간 베이스 수만큼만 루타로 인정한다.
/// 예: 3루 주자가 결승점을 올린 2루타는 단타, 2루 주자면 2루타. 엔진은 원래 결과를 그대로 둔다.
PlateOutcome creditedOutcome(PlateAppearanceLog log) {
  final o = log.outcome;
  if (log.after.end != GameEnd.walkOff || (o != PlateOutcome.doubleHit && o != PlateOutcome.triple)) return o;
  final scored = log.transition.scored;
  if (scored.isEmpty) return o;
  final base = log.before.bases.indexOf(scored.last); // 0: 1루, 1: 2루, 2: 3루
  if (base < 0) return o;
  final advanced = 3 - base; // 결승 주자가 나아간 베이스 수
  final hitBases = o == PlateOutcome.doubleHit ? 2 : 3;
  return switch (advanced < hitBases ? advanced : hitBases) {
    1 => PlateOutcome.single,
    2 => PlateOutcome.doubleHit,
    _ => PlateOutcome.triple,
  };
}

bool isHit(PlateOutcome o) =>
    o == PlateOutcome.single ||
    o == PlateOutcome.doubleHit ||
    o == PlateOutcome.triple ||
    o == PlateOutcome.homeRun;

String positionLabel(String code) => switch (code) {
      'C' => '포수',
      '1B' => '1루수',
      '2B' => '2루수',
      '3B' => '3루수',
      'SS' => '유격수',
      'LF' => '좌익수',
      'CF' => '중견수',
      'RF' => '우익수',
      'DH' => '지명타자',
      _ => code,
    };

String halfLabel(int inning, bool isTop) => '$inning회${isTop ? '초' : '말'}';

String endLabel(GameEnd end) => switch (end) {
      GameEnd.homeAheadAfterTop => '9회말 없이 종료',
      GameEnd.walkOff => '끝내기',
      GameEnd.regulation => '9회 종료',
      GameEnd.extraInnings => '연장 종료',
      GameEnd.tie => '$maxInnings회 무승부',
    };

/// ".265"처럼 앞의 0을 뺀 타율 표기.
String avg(double? v) {
  if (v == null) return '-';
  final s = v.toStringAsFixed(3);
  return s.startsWith('0') ? s.substring(1) : s;
}

String era(double? v) => v == null ? '-' : v.toStringAsFixed(2);

/// 주자 상태를 "1·2루", "만루", "주자 없음"으로.
String basesLabel(List<String?> bases) {
  final on = [for (var i = 0; i < 3; i++) if (bases[i] != null) i + 1];
  if (on.isEmpty) return '주자 없음';
  if (on.length == 3) return '만루';
  return '${on.join('·')}루';
}

/// 한국어 줄바꿈을 어절 단위로 (CSS word-break: keep-all과 같은 효과).
/// Flutter는 한글을 음절마다 끊을 수 있어서, 어절 안 글자 사이에 WORD JOINER(U+2060)를 넣는다.
String keepAll(String text) => text
    .split(' ')
    .map((word) => word.split('').join('\u2060'))
    .join(' ');

/// 이름 뒤 목적격 조사: 받침이 있으면 "을", 없으면 "를". 한글이 아니면 "을(를)".
String withObject(String name) {
  if (name.isEmpty) return name;
  final c = name.codeUnitAt(name.length - 1);
  if (c < 0xAC00 || c > 0xD7A3) return '$name을(를)';
  return (c - 0xAC00) % 28 == 0 ? '$name를' : '$name을';
}

/// 전광판식 한 글자 포지션: 포수 "포", 유격수 "유", 중견수 "중", 1루수 "1".
String positionShort(String code) => switch (code) {
      'C' => '포',
      '1B' => '1',
      '2B' => '2',
      '3B' => '3',
      'SS' => '유',
      'LF' => '좌',
      'CF' => '중',
      'RF' => '우',
      'DH' => '지',
      _ => code,
    };

/// 엔진은 타석 단위로만 시뮬레이션하므로 투구수는 결과로 추정한다.
/// 결과별 KBO 평균에 가깝게(삼진 약 4.5, 볼넷 약 5.5, 몸에 맞는 공 약 2.5, 인플레이 약 3개)
/// 타석의 난수 상태로 정해 같은 경기는 언제 다시 봐도 같은 값이 나온다.
int estimatedPitches(PlateAppearanceLog log) {
  final r = (log.randomState ^ (log.number * 2654435761)) & 0x7fffffff;
  return switch (log.outcome) {
    PlateOutcome.strikeout => 3 + r % 4,
    PlateOutcome.walk => 4 + r % 4,
    PlateOutcome.hitByPitch => 1 + r % 4,
    _ => 1 + r % 5,
  };
}
