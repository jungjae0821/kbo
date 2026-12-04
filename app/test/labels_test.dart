import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kbo_app/data/app_data.dart';
import 'package:kbo_app/state/labels.dart';
import 'package:kbo_engine/kbo_engine.dart';

void main() {
  test('아웃 중 생긴 상황은 병살타·희생플라이·진루타로 보인다', () {
    final data = AppData.parse(File('assets/data/season_dataset.json').readAsStringSync());
    final ids = data.season.teams.keys.toList();
    final seen = <PlayNote, String>{};
    for (var seed = 0; seed < 50 && seen.length < PlayNote.values.length; seed++) {
      final engine = GameEngine(
        dataset: data.season,
        awayTeamId: ids[0],
        homeTeamId: ids[1],
        seed: 1000003 * (seed + 1),
        gameId: 'labels-$seed',
      )..playToEnd();
      for (final log in engine.logs) {
        final note = log.transition.note;
        if (note != null) seen[note] = playLabel(log);
      }
    }
    expect(seen, {
      PlayNote.doublePlay: '병살타',
      PlayNote.runScoredOnOut: '희생플라이',
      PlayNote.runnerAdvancedOnOut: '진루타',
    });
  });

  group('끝내기 안타는 결승 주자가 나아간 만큼만 루타로 인정한다 (규칙 9.06(f))', () {
    final probs = EventProbabilities.fromJson({for (final o in PlateOutcome.values) o.key: o == PlateOutcome.otherOut ? 1.0 : 0.0});

    PlateAppearanceLog walkOff(PlateOutcome outcome, List<String?> bases, {int away = 3, int home = 2}) {
      final before = GameState(
        inning: 9,
        isTop: false,
        bases: bases,
        awayScore: away,
        homeScore: home,
        awayInnings: const [0, 0, 0, 0, 0, 0, 0, 0, 0],
        homeInnings: const [0, 0, 0, 0, 0, 0, 0, 0, 0],
      );
      final t = applyPlateAppearance(before, 'batter', outcome);
      return PlateAppearanceLog(
        number: 1, inning: 9, isTop: false, batterId: 'batter', pitcherId: 'p',
        outcome: outcome, probabilities: probs, draw: 0, randomState: 0, before: before, transition: t,
      );
    }

    test('3루 주자가 결승점을 올린 2루타는 단타', () {
      final log = walkOff(PlateOutcome.doubleHit, ['r1', null, 'r3'], away: 2, home: 2);
      expect(log.after.end, GameEnd.walkOff);
      expect(creditedOutcome(log), PlateOutcome.single);
      expect(playLabel(log), '끝내기 단타');
    });

    test('2루 주자가 결승점을 올린 3루타는 2루타', () {
      final log = walkOff(PlateOutcome.triple, [null, 'r2', null], away: 2, home: 2);
      expect(creditedOutcome(log), PlateOutcome.doubleHit);
      expect(playLabel(log), '끝내기 2루타');
    });

    test('2점이 필요해 2루 주자가 결승점이면 2루타 그대로', () {
      final log = walkOff(PlateOutcome.doubleHit, [null, 'r2', 'r3']);
      expect(log.transition.scored, ['r3', 'r2']);
      expect(creditedOutcome(log), PlateOutcome.doubleHit);
    });

    test('홈런·볼넷은 그대로, 끝내기가 아니면 바꾸지 않는다', () {
      expect(playLabel(walkOff(PlateOutcome.homeRun, [null, null, 'r3'], away: 2, home: 2)), '끝내기 홈런');
      expect(playLabel(walkOff(PlateOutcome.walk, ['r1', 'r2', 'r3'], away: 2, home: 2)), '끝내기 볼넷');
      final notEnd = walkOff(PlateOutcome.doubleHit, [null, null, 'r3'], away: 5, home: 2);
      expect(notEnd.after.end, isNull);
      expect(creditedOutcome(notEnd), PlateOutcome.doubleHit);
      expect(playLabel(notEnd), '2루타');
    });
  });
}
