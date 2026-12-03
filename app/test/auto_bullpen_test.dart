import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kbo_app/data/app_data.dart';
import 'package:kbo_app/state/auto_bullpen.dart';
import 'package:kbo_app/state/box_score.dart';
import 'package:kbo_engine/kbo_engine.dart';

void main() {
  final data = AppData.parse(File('assets/data/season_dataset.json').readAsStringSync());
  final ids = data.season.teams.keys.toList();

  GameEngine play(int seed, String away, String home, String auto) {
    final g = GameEngine(dataset: data.season, awayTeamId: away, homeTeamId: home, seed: seed);
    while (!g.state.isFinished) {
      autoPitchingChange(g, data, auto);
      g.step();
    }
    return g;
  }

  test('상대 팀만 자동 교체하고, 선발은 6회 전후에 내려가며, 이어하기로 똑같이 되살아난다', () {
    var games = 0, starterInnings = 0, relievers = 0;
    for (var seed = 1; seed <= 120; seed++) {
      final away = ids[seed % 10], home = ids[(seed * 7 + 3) % 10];
      if (away == home) continue;
      final g = play(seed, away, home, home);
      games++;
      expect(g.substitutions.every((s) => s.teamId == home && s.kind == SubstitutionKind.pitcher), isTrue);
      final box = BoxScore.from(g);
      starterInnings += box.home.pitchers.first.outs;
      relievers += box.home.pitchers.length - 1;
      // 9회 이후 세이브 상황이면 세이브가 가장 많은 투수 쪽으로 간다: 마무리는 구원투수.
      if (box.home.pitchers.length > 1) {
        expect(data.player(box.home.pitchers.last.playerId).pitcherStarts < 10 ||
            g.pitcherCandidates(home).every((id) => data.player(id).pitcherStarts >= 10), isTrue);
      }
      final restored = GameEngine.restore(data.season, jsonDecode(jsonEncode(g.toCheckpoint())) as Map<String, dynamic>);
      expect(restored.toJson(), g.toJson());
    }
    final avgStarterInnings = starterInnings / games / 3;
    final avgRelievers = relievers / games;
    expect(avgStarterInnings, inInclusiveRange(4.5, 7.2), reason: '선발 평균 $avgStarterInnings이닝');
    expect(avgRelievers, inInclusiveRange(0.8, 4.5), reason: '경기당 구원 $avgRelievers명');
  });

  test('공격 중이거나 첫 타자 전에는 바꾸지 않는다', () {
    final g = GameEngine(dataset: data.season, awayTeamId: ids[0], homeTeamId: ids[1], seed: 3);
    expect(autoPitchingChange(g, data, ids[1]), isNull); // 첫 타자 전
    expect(autoPitchingChange(g, data, ids[0]), isNull); // 원정은 1회초 공격 중
  });

  test('정한 불펜 운용: 상황에 맞는 역할에서 정한 순서대로 오르고, 모든 투수가 늘 나오지는 않는다', () {
    var closerUsed = 0, games = 0, completeGames = 0, knockouts = 0, notAllUsed = 0;
    for (var seed = 1; seed <= 160; seed++) {
      final away = ids[seed % 10], home = ids[(seed * 3 + 1) % 10];
      if (away == home) continue;
      final g = GameEngine(dataset: data.season, awayTeamId: away, homeTeamId: home, seed: seed);
      final plans = {
        for (final t in [away, home]) t: BullpenPlan.suggested(data, t, g.startingPitcherFor(t)),
      };
      while (!g.state.isFinished) {
        for (final t in [away, home]) {
          autoPitchingChange(g, data, t, plan: plans[t]);
        }
        g.step();
      }
      games++;
      final box = BoxScore.from(g);
      for (final t in [away, home]) {
        final plan = plans[t]!;
        final ins = [for (final s in g.substitutions) if (s.teamId == t) s.inPlayerId];
        // 역할마다 정한 순서의 앞부분부터 나온다.
        for (final group in [plan.setup, plan.long]) {
          final used = [for (final id in ins) if (group.contains(id)) id];
          expect(used, group.take(used.length).toList(), reason: 'seed $seed $t');
        }
        // 선발 요원은 계획과 남은 구원을 다 쓰기 전에는 나오지 않는다.
        if (ins.length < plan.all.length) {
          expect(ins.every((id) => !isStartingPitcher(data.player(id))), isTrue, reason: 'seed $seed $t');
        }
        if (plan.closer != null && ins.contains(plan.closer)) closerUsed++;
        if (ins.length < plan.all.length) notAllUsed++;
        final side = t == home ? box.home : box.away;
        if (side.pitchers.length == 1) completeGames++;
        if (side.pitchers.first.outs < 15) knockouts++;
      }
      final restored = GameEngine.restore(data.season, jsonDecode(jsonEncode(g.toCheckpoint())) as Map<String, dynamic>);
      expect(restored.toJson(), g.toJson());
    }
    expect(games, greaterThan(100));
    expect(closerUsed, greaterThan(0));
    expect(completeGames, greaterThan(0), reason: '완투가 한 번은 나온다');
    expect(knockouts, greaterThan(0), reason: '조기 강판이 한 번은 나온다');
    expect(notAllUsed / (games * 2), greaterThan(0.9), reason: '대부분 경기에서 계획한 불펜 일부만 나온다');
  });

  test('불펜 운용 편집: 다른 칸에 있던 투수를 고르면 자리를 맞바꾸고, 저장 형식으로 되살린다', () {
    final t = ids.first;
    final starter = data.season.lineups[t]!.pitcherId;
    final plan = BullpenPlan.suggested(data, t, starter);
    expect(plan.setup.length, BullpenPlan.setupSize);
    expect(plan.long.length, BullpenPlan.longSize);
    expect(plan.all.contains(starter), isFalse);
    expect(plan.all.every((id) => !isStartingPitcher(data.player(id))), isTrue);
    expect(plan.closer, isNotNull);
    expect(plan.all.toSet().length, BullpenPlan.slotCount);

    final swapped = plan.withSlot(0, plan.slots[4]!);
    expect(swapped.slots[0], plan.slots[4]);
    expect(swapped.slots[4], plan.slots[0]);
    expect(swapped.roleOf(plan.slots[4]!), BullpenRole.setup);
    final closerSwap = plan.withSlot(BullpenPlan.slotCount - 1, plan.slots[1]!);
    expect(closerSwap.closer, plan.slots[1]);
    expect(closerSwap.slots[1], plan.closer);
    expect(BullpenPlan.slotLabel(0), '필승조 1');
    expect(BullpenPlan.slotLabel(4), '추격조 2');
    expect(BullpenPlan.slotLabel(6), '마무리');
    expect(plan.without(plan.slots[2]!).slots[2], isNull);

    final back = BullpenPlan.fromJson(jsonDecode(jsonEncode(swapped.toJson())));
    expect(back!.sameAs(swapped), isTrue);
    // 이전 저장 형식(계투 순서)은 앞 3명 필승조, 나머지 추격조로 옮긴다.
    final old = BullpenPlan.fromJson({'order': ['a', 'b', 'c', 'd'], 'closer': 'z'})!;
    expect(old.setup, ['a', 'b', 'c']);
    expect(old.long, ['d']);
    expect(old.closer, 'z');
    expect(BullpenPlan.fromJson({'order': [1, 2]}), isNull);
  });
}
