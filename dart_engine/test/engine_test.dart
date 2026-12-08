// Dependency-free test runner: dart run test/engine_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../lib/kbo_engine.dart';

int passed = 0;
final failures = <String>[];
final checks = <Map<String, dynamic>>[];

void check(bool condition, String message) {
  if (!condition) throw StateError(message);
}

void equal(Object? actual, Object? expected) {
  check(jsonEncode(actual) == jsonEncode(expected), '$actual != $expected');
}

void throws(void Function() action) {
  var didThrow = false;
  try {
    action();
  } catch (_) {
    didThrow = true;
  }
  check(didThrow, 'Expected an exception');
}

void test(String name, void Function() action) {
  try {
    action();
    passed++;
    checks.add({'name': name, 'passed': true});
    stdout.writeln('PASS $name');
  } catch (error, stack) {
    failures.add(name);
    checks.add({'name': name, 'passed': false, 'error': error.toString()});
    stderr.writeln('FAIL $name: $error\n$stack');
  }
}

Map<String, dynamic> profile(List<double> values) => {
      for (final event in PlateOutcome.values) event.key: values[event.index],
    };

GameState late({
  int inning = 9,
  bool top = false,
  int outs = 0,
  int away = 0,
  int home = 0,
  List<String?> bases = const [null, null, null],
}) =>
    GameState(
      inning: inning,
      isTop: top,
      outs: outs,
      awayScore: away,
      homeScore: home,
      bases: bases,
      awayInnings: [away, ...List<int>.filled(inning - 1, 0)],
      homeInnings: [home, ...List<int?>.filled(inning - 2, 0), top ? null : 0],
    );

/// 2.0.0 base running: no advancement on outs beyond runs from third.
const rates200 = BaserunningRates(
  runnerFromSecondToThirdOnOut: 0,
  runnerFromFirstToSecondOnOut: 0,
);

void main(List<String> args) {
  final datasetPath = args.isEmpty
      ? '../kbo_data/kbo_2026_138278/app/season_dataset.json'
      : args.first;
  final raw =
      jsonDecode(File(datasetPath).readAsStringSync()) as Map<String, dynamic>;
  Map<String, dynamic> copy() =>
      jsonDecode(jsonEncode(raw)) as Map<String, dynamic>;
  final dataset = SeasonDataset.fromJson(raw);

  test('real dataset: 10 teams, 591 players, 10 validated lineups', () {
    equal(
      [dataset.teams.length, dataset.players.length, dataset.lineups.length],
      [10, 591, 10],
    );
  });
  test('reject unsupported schema and rule versions', () {
    for (final key in ['schema_version', 'rules']) {
      final value = copy();
      if (key == 'rules') {
        value['rules']['version'] = '1.0.0';
      } else {
        value[key] = '2.0.0';
      }
      throws(() => SeasonDataset.fromJson(value));
    }
  });
  test('reject changed combination rule or event order', () {
    final a = copy();
    a['rules']['matchup'] = 'multiply';
    throws(() => SeasonDataset.fromJson(a));
    final b = copy();
    b['rules']['events'] = (b['rules']['events'] as List).reversed.toList();
    throws(() => SeasonDataset.fromJson(b));
    final c = copy();
    c['rules']['max_innings'] = 12;
    throws(() => SeasonDataset.fromJson(c));
  });
  test('reject duplicate player IDs and unknown player references', () {
    final a = copy();
    a['players'].add(a['players'][0]);
    throws(() => SeasonDataset.fromJson(a));
    final b = copy();
    b['lineups'][0]['starting_pitcher_id'] = 'unknown';
    throws(() => SeasonDataset.fromJson(b));
  });
  test(
    'reject wrong affiliation, duplicate batters, missing slots and positions',
    () {
      for (var mutation = 0; mutation < 4; mutation++) {
        final value = copy();
        final order = value['lineups'][0]['batting_order'] as List;
        if (mutation == 0) {
          final id = order[0]['player_id'];
          (value['players'] as List).firstWhere(
            (p) => p['player_id'] == id,
          )['assigned_team_id'] = 'unknown';
        } else if (mutation == 1) {
          order[1]['player_id'] = order[0]['player_id'];
        } else if (mutation == 2) {
          order.removeLast();
        } else {
          order[1]['position_code'] = order[0]['position_code'];
        }
        throws(() => SeasonDataset.fromJson(value));
      }
    },
  );
  test('reject zero sample and fallback profiles for selected players', () {
    for (final zero in [true, false]) {
      final value = copy();
      final id = value['lineups'][0]['starting_pitcher_id'];
      final p = (value['players'] as List).firstWhere(
        (p) => p['player_id'] == id,
      )['engine_profiles']['pitching'];
      if (zero) {
        p['sample_size'] = 0;
      } else {
        p['fallback_reason'] = 'missing_required_fields';
      }
      throws(() => SeasonDataset.fromJson(value));
    }
  });
  test(
      'reject missing, negative, nonfinite, all-zero and unnormalized probabilities',
      () {
    for (final invalid in [-0.1, double.nan, double.infinity, '0.5', null, 2]) {
      final value = profile([0, 0, 0, 0, 0, 0, 0, 1]);
      value['strikeout'] = invalid;
      throws(() => EventProbabilities.fromJson(value));
    }
    throws(() => EventProbabilities.fromJson(profile(List.filled(8, 0))));
    throws(() => EventProbabilities.fromJson(profile(List.filled(8, 0.5))));
  });
  test('matchup uses arithmetic mean without applying a second prior', () {
    final a = EventProbabilities.fromJson(profile([1, 0, 0, 0, 0, 0, 0, 0]));
    final b = EventProbabilities.fromJson(profile([0, 1, 0, 0, 0, 0, 0, 0]));
    final mixed = EventProbabilities.matchup(a, b);
    equal(mixed.values, [0.5, 0.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]);
    equal(mixed.sample(0).key, 'strikeout');
    equal(mixed.sample(0.499999).key, 'strikeout');
    equal(mixed.sample(0.5).key, 'walk');
    equal(mixed.sample(0.999999999).key, 'walk');
    for (final draw in [-0.1, 1.0, double.nan, double.infinity]) {
      throws(() => mixed.sample(draw));
    }
  });
  test('each of eight outcomes is selectable, including zero-weight edges', () {
    for (final event in PlateOutcome.values) {
      final weights = List<double>.filled(8, 0)..[event.index] = 1;
      final p = EventProbabilities.fromJson(profile(weights));
      equal(p.sample(0).key, event.key);
      equal(p.sample(0.999999999999).key, event.key);
    }
  });
  test('PRNG known vectors, seed validation and deterministic sequence', () {
    final random = SeededRandom(0);
    final states = <int>[];
    for (var i = 0; i < 3; i++) {
      random.nextDouble();
      states.add(random.state);
    }
    equal(states, [16807, 282475249, 1622650073]);
    throws(() => SeededRandom(-1));
    throws(() => SeededRandom(2147483646));
    final a = SeededRandom(42), b = SeededRandom(42);
    for (var i = 0; i < 100; i++) {
      equal(a.nextDouble(), b.nextDouble());
    }
  });
  test('walk and hit by pitch force advances for all eight base configurations', () {
    final expectedBases = [
      ['B', null, null],
      ['B', '1', null],
      ['B', '2', null],
      ['B', '1', '2'],
      ['B', null, '3'],
      ['B', '1', '3'],
      ['B', '2', '3'],
      ['B', '1', '2'],
    ];
    for (var mask = 0; mask < 8; mask++) {
      final bases = List<String?>.generate(
        3,
        (i) => mask & (1 << i) == 0 ? null : '${i + 1}',
      );
      for (final free in [PlateOutcome.walk, PlateOutcome.hitByPitch]) {
        final result = advanceBases(bases, 'B', free);
        equal(result.bases, expectedBases[mask]);
        equal(result.scored, mask == 7 ? ['3'] : []);
        equal(result.outsAdded, 0);
      }
    }
  });
  test('all hit distances with loaded bases and scoring order', () {
    final outcomes = [
      PlateOutcome.single,
      PlateOutcome.doubleHit,
      PlateOutcome.triple,
      PlateOutcome.homeRun,
    ];
    final expectedBases = [
      ['B', '1', '2'],
      [null, 'B', '1'],
      [null, null, 'B'],
      [null, null, null],
    ];
    final expectedScored = [
      ['3'],
      ['3', '2'],
      ['3', '2', '1'],
      ['3', '2', '1', 'B'],
    ];
    for (var i = 0; i < 4; i++) {
      final result = advanceBases(['1', '2', '3'], 'B', outcomes[i]);
      equal(result.bases, expectedBases[i]);
      equal(result.scored, expectedScored[i]);
    }
  });
  test(
    'runner conservation and no mutation for every base/outcome/out/draw case',
    () {
      for (var mask = 0; mask < 8; mask++) {
        for (final outcome in PlateOutcome.values) {
          for (final outs in [0, 1, 2]) {
            // 0.0 makes every situational event happen, null makes none.
            for (final value in [null, 0.0]) {
              final bases = List<String?>.generate(
                3,
                (i) => mask & (1 << i) == 0 ? null : '${i + 1}',
              );
              final before = List<String?>.of(bases);
              final result = advanceBases(
                bases,
                'B',
                outcome,
                outs: outs,
                draw: value == null ? null : () => value,
              );
              final remaining = result.bases.whereType<String>().toList();
              final all = [...remaining, ...result.scored];
              final inningOver = outs + result.outsAdded >= 3;
              if (!inningOver) {
                // Every runner and the batter is on base, scored, or out.
                equal(
                  all.length + result.outsAdded,
                  bases.whereType<String>().length + 1,
                );
              }
              check(!all.contains('B') || result.outsAdded == 0,
                  'Batter out but still on base');
              check(!inningOver || result.scored.isEmpty,
                  'No run on a play that ends the inning');
              equal(all.toSet().length, all.length);
              equal(bases, before);
            }
          }
        }
      }
    },
  );
  test('situational base running on hits', () {
    final hit = advanceBases(['1', '2', null], 'B', PlateOutcome.single,
        draw: () => 0.0);
    equal(hit.scored, ['2']);
    equal(hit.bases, ['B', null, '1']);
    equal(hit.draws.length, 2);
    final held = advanceBases(['1', '2', null], 'B', PlateOutcome.single,
        draw: () => 0.99);
    equal(held.scored, []);
    equal(held.bases, ['B', '1', '2']);
    final blocked = advanceBases(['1', null, '3'], 'B', PlateOutcome.single,
        draw: () => 0.99);
    equal(blocked.bases, ['B', '1', null]);
    equal(blocked.scored, ['3']);
    final two = advanceBases(['1', null, null], 'B', PlateOutcome.doubleHit,
        draw: () => 0.0);
    equal(two.scored, ['1']);
    equal(two.bases, [null, 'B', null]);
  });
  test('double play and runs scoring on outs follow the out count', () {
    final dp = advanceBases(['1', null, '3'], 'B', PlateOutcome.otherOut,
        outs: 0, draw: () => 0.0);
    equal([dp.outsAdded, dp.scored, dp.bases, dp.note?.key],
        [2, ['3'], [null, null, null], 'double_play']);
    final endsInning = advanceBases(['1', null, '3'], 'B',
        PlateOutcome.otherOut, outs: 1, draw: () => 0.0);
    equal([endsInning.outsAdded, endsInning.scored], [2, []]);
    final twoOuts = advanceBases(['1', null, '3'], 'B', PlateOutcome.otherOut,
        outs: 2, draw: () => 0.0);
    equal([twoOuts.outsAdded, twoOuts.scored, twoOuts.draws], [1, [], []]);
    final sacFly = advanceBases([null, '2', '3'], 'B', PlateOutcome.otherOut,
        outs: 1, draw: () => 0.0);
    equal([sacFly.outsAdded, sacFly.scored, sacFly.bases, sacFly.note?.key],
        [1, ['3'], [null, null, '2'], 'run_scored_on_out']);
    final sacFly200 = advanceBases([null, '2', '3'], 'B',
        PlateOutcome.otherOut,
        outs: 1, draw: () => 0.0, rates: rates200);
    equal([sacFly200.scored, sacFly200.bases, sacFly200.draws.length],
        [['3'], [null, '2', null], 1]);
    final strikeout = advanceBases(['1', null, '3'], 'B',
        PlateOutcome.strikeout, draw: () => 0.0);
    equal([strikeout.outsAdded, strikeout.scored], [1, []]);
    final play = applyPlateAppearance(
      GameState(outs: 1, bases: ['1', null, '3']),
      'B',
      PlateOutcome.otherOut,
      draw: () => 0.0,
    );
    equal([play.state.awayScore, play.state.isTop, play.outsAfterPlay],
        [0, false, 3]);
  });
  test('runners on first and second advance on outs when the base is open',
      () {
    const out = PlateOutcome.otherOut;
    BaseAdvance play(List<String?> bases, double value, {int outs = 0}) =>
        advanceBases(bases, 'B', out, outs: outs, draw: () => value);
    // Draw 0.30: below 0.35 (second to third), above 0.20 (first to second),
    // above the 0.18 double play rate.
    final second = play([null, '2', null], 0.30);
    equal([second.bases, second.scored, second.note?.key],
        [[null, null, '2'], [], 'runner_advanced_on_out']);
    // 0.185: not a double play (>= 0.18), then first to second (< 0.20).
    final first = play(['1', null, null], 0.185);
    equal([first.outsAdded, first.bases], [1, [null, '1', null]]);
    final doublePlay = play(['1', null, null], 0.1);
    equal([doublePlay.outsAdded, doublePlay.note?.key], [2, 'double_play']);
    // Double play and second-to-third are drawn; first-to-second is not,
    // because second stays occupied.
    final stays = play(['1', '2', null], 0.99);
    equal([stays.bases, stays.draws.length, stays.note], [['1', '2', null], 2, null]);
    // Second-to-third happens first, which opens second for the runner on first.
    final both = play(['1', '2', null], 0.19);
    equal([both.outsAdded, both.bases], [1, [null, '1', '2']]);
    // Third occupied: the runner on second holds; second occupied: first holds.
    final blocked = play(['1', '2', '3'], 0.99);
    equal(blocked.bases, ['1', '2', '3']);
    // Two outs: the out ends the inning, nothing is drawn.
    final twoOuts = play([null, '2', null], 0.0, outs: 2);
    equal([twoOuts.bases, twoOuts.draws], [[null, '2', null], []]);
    // With 2.0.0 rates the new rules draw nothing, so old games replay.
    final old = advanceBases(['1', '2', null], 'B', out,
        outs: 0, draw: () => 0.99, rates: rates200);
    equal([old.bases, old.draws.length], [['1', '2', null], 1]);
  });
  test('strikeout and other out preserve runners and add one out', () {
    for (final outcome in [PlateOutcome.strikeout, PlateOutcome.otherOut]) {
      final result = advanceBases(['1', null, '3'], 'B', outcome);
      equal(result.bases, ['1', null, '3']);
      equal(result.scored, []);
      equal(result.outsAdded, 1);
    }
  });
  test(
      'third out clears bases, switches sides and records third out in log detail',
      () {
    final before = GameState(
      outs: 2,
      bases: ['1', null, '3'],
      awayBattingIndex: 8,
    );
    final play = applyPlateAppearance(before, 'B', PlateOutcome.strikeout);
    equal(play.outsAfterPlay, 3);
    equal(play.basesAfterPlay, ['1', null, '3']);
    equal(play.state.bases, [null, null, null]);
    equal(play.state.outs, 0);
    check(!play.state.isTop, 'Expected bottom half');
    equal(play.state.awayBattingIndex, 0);
    equal(before.outs, 2);
  });
  test('team batting orders continue across innings independently', () {
    var state = GameState();
    for (var i = 0; i < 6; i++) {
      state = applyPlateAppearance(state, 'B', PlateOutcome.otherOut).state;
    }
    equal(
      [
        state.inning,
        state.isTop,
        state.awayBattingIndex,
        state.homeBattingIndex,
      ],
      [2, true, 3, 3],
    );
    equal(state.awayInnings, [0, 0]);
    equal(state.homeInnings, [0, null]);
  });
  test('skip bottom ninth when home is ahead', () {
    final state = applyPlateAppearance(
      late(top: true, outs: 2, away: 1, home: 2),
      'B',
      PlateOutcome.strikeout,
    ).state;
    equal(state.end?.name, 'homeAheadAfterTop');
    equal(state.homeInnings.last, null);
  });
  test('play bottom ninth when tied or away is ahead', () {
    for (final away in [0, 1]) {
      final state = applyPlateAppearance(
        late(top: true, outs: 2, away: away),
        'B',
        PlateOutcome.otherOut,
      ).state;
      check(!state.isFinished && !state.isTop, 'Expected bottom ninth');
      equal(state.homeInnings.last, 0);
    }
  });
  test('non-HR walk-off only credits winning run; HR credits all runners', () {
    for (final event in [
      PlateOutcome.doubleHit,
      PlateOutcome.triple,
      PlateOutcome.homeRun,
    ]) {
      final play = applyPlateAppearance(
        late(bases: ['1', '2', '3']),
        'B',
        event,
      );
      equal(play.state.end?.name, 'walkOff');
      equal(play.state.homeScore, event == PlateOutcome.homeRun ? 4 : 1);
    }
    final walk = applyPlateAppearance(
      late(outs: 2, bases: ['1', '2', '3']),
      'B',
      PlateOutcome.walk,
    );
    equal(walk.state.homeScore, 1);
    equal(walk.state.end?.name, 'walkOff');
  });
  test('ninth inning away win and extra-inning away win', () {
    for (final inning in [9, 10, 11]) {
      final state = applyPlateAppearance(
        late(inning: inning, away: 1, outs: 2),
        'B',
        PlateOutcome.strikeout,
      ).state;
      equal(state.end?.name, inning == 9 ? 'regulation' : 'extraInnings');
    }
  });
  test('tie after ninth starts tenth; tie after eleventh ends game', () {
    final extra = applyPlateAppearance(
      late(outs: 2),
      'B',
      PlateOutcome.otherOut,
    ).state;
    equal([extra.inning, extra.isTop, extra.isFinished], [10, true, false]);
    final end = applyPlateAppearance(
      late(inning: 11, outs: 2),
      'B',
      PlateOutcome.otherOut,
    ).state;
    equal(end.end?.name, 'tie');
    throws(() => applyPlateAppearance(end, 'B', PlateOutcome.homeRun));
    throws(() => applyPlateAppearance(
        late(inning: 12, outs: 0), 'B', PlateOutcome.strikeout));
  });
  test('walk-off allowed in extras and tying run does not finish game', () {
    final walkoff = applyPlateAppearance(
      late(inning: 11, bases: [null, null, '3']),
      'B',
      PlateOutcome.single,
    ).state;
    equal(walkoff.end?.name, 'walkOff');
    final tying = applyPlateAppearance(
      late(inning: 9, away: 1, bases: [null, null, '3']),
      'B',
      PlateOutcome.single,
    ).state;
    check(!tying.isFinished, 'Tying run must not end game');
    equal(tying.homeScore, 1);
  });
  test('all-out full game ends at exactly 66 PAs, 11 innings', () {
    var state = GameState();
    while (!state.isFinished) {
      state = applyPlateAppearance(state, 'B', PlateOutcome.strikeout).state;
    }
    equal(
      [state.plateAppearances, state.inning, state.awayScore, state.homeScore],
      [66, 11, 0, 0],
    );
    equal(state.end?.name, 'tie');
  });
  final ids = dataset.teams.keys.toList();
  GameEngine engine(int seed, {String? id}) => GameEngine(
        dataset: dataset,
        awayTeamId: ids[0],
        homeTeamId: ids[1],
        seed: seed,
        gameId: id ?? 'test-$seed',
      );
  test(
    'same seed and inputs reproduce full JSON; step and playToEnd agree',
    () {
      final a = engine(42), b = engine(42);
      a.playToEnd();
      while (!b.state.isFinished) {
        b.step();
      }
      equal(a.toJson(), b.toJson());
      throws(() => a.step());
      final count = a.logs.length;
      a.playToEnd();
      equal(a.logs.length, count);
    },
  );
  test('different seeds change play sequence; generated match IDs differ', () {
    final a = engine(42), b = engine(43);
    a.playToEnd();
    b.playToEnd();
    check(
      jsonEncode(a.logs.map((l) => l.draw).toList()) !=
          jsonEncode(b.logs.map((l) => l.draw).toList()),
      'Different seeds must vary',
    );
    final c = GameEngine(
      dataset: dataset,
      awayTeamId: ids[0],
      homeTeamId: ids[1],
      seed: 42,
    );
    final d = GameEngine(
      dataset: dataset,
      awayTeamId: ids[0],
      homeTeamId: ids[1],
      seed: 42,
    );
    check(c.gameId != d.gameId, 'Generated IDs must differ');
  });
  test('reject identical and unknown teams', () {
    throws(
      () => GameEngine(
        dataset: dataset,
        awayTeamId: ids[0],
        homeTeamId: ids[0],
        seed: 1,
      ),
    );
    throws(
      () => GameEngine(
        dataset: dataset,
        awayTeamId: 'unknown',
        homeTeamId: ids[1],
        seed: 1,
      ),
    );
  });
  test(
      'real-data games: totals, starter use, logs, score continuity, immutable snapshots',
      () {
    for (var i = 0; i < 10; i++) {
      final game = GameEngine(
        dataset: dataset,
        awayTeamId: ids[i],
        homeTeamId: ids[(i + 1) % 10],
        seed: 100 + i,
        gameId: 'pair-$i',
      );
      game.playToEnd();
      final state = game.state;
      equal(
        state.awayInnings.whereType<int>().fold<int>(0, (a, b) => a + b),
        state.awayScore,
      );
      equal(
        state.homeInnings.whereType<int>().fold<int>(0, (a, b) => a + b),
        state.homeScore,
      );
      equal(state.plateAppearances, game.logs.length);
      check(state.inning >= 9 && state.inning <= maxInnings,
          'Invalid final inning');
      var awayPAs = 0, homePAs = 0;
      for (final log in game.logs) {
        final battingTeam = log.isTop ? game.awayTeamId : game.homeTeamId;
        final defendingTeam = log.isTop ? game.homeTeamId : game.awayTeamId;
        equal(log.pitcherId, dataset.lineups[defendingTeam]!.pitcherId);
        final battingIndex = (log.isTop ? awayPAs++ : homePAs++) % 9;
        equal(
          log.batterId,
          dataset.lineups[battingTeam]!.battingOrder[battingIndex].playerId,
        );
        equal(
          log.after.awayScore +
              log.after.homeScore -
              log.before.awayScore -
              log.before.homeScore,
          log.transition.scored.length,
        );
        check(
          (log.probabilities.values.fold(0.0, (a, b) => a + b) - 1).abs() <
              1e-12,
          'Probability sum',
        );
        if (log.number > 1) {
          equal(game.logs[log.number - 2].after.toJson(), log.before.toJson());
        }
      }
      throws(() => state.bases[0] = 'mutation');
      throws(() => game.logs.clear());
      stdout.writeln(
        '  ${game.awayTeamId} ${state.awayScore}:${state.homeScore} ${game.homeTeamId} (${state.end!.name})',
      );
    }
  });
  void replays(String path, BaserunningRates rates) {
    final file = File(path);
    check(file.existsSync(), 'Run from dart_engine/ so the example is found');
    final example = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final game = GameEngine(
      dataset: dataset,
      awayTeamId: example['away_team_id'] as String,
      homeTeamId: example['home_team_id'] as String,
      seed: example['seed'] as int,
      gameId: example['game_id'] as String,
      baserunning: rates,
      // The saved examples predate calibrated team strengths.
      teamStrength: TeamStrengthTable.neutral,
    )..playToEnd();
    final now = game.toJson();
    for (final key in ['state', 'plate_appearances', 'random_state']) {
      equal(now[key], example[key]);
    }
    equal(now['substitutions'], []);
  }

  test('2.1.0 without substitutions replays the saved example exactly', () {
    replays('../outputs/engine_2_1_0_example_game.json',
        GameEngine.defaultBaserunning);
  });
  test('2.1.0 with advancement on outs off still replays the 2.0.0 example',
      () {
    replays('../outputs/engine_2_0_0_example_game.json', rates200);
  });
  test('pitching change: new pitcher faces later batters, no re-entry', () {
    final game = engine(7);
    final home = ids[1];
    final starter = game.pitcherFor(home);
    final reliever = game.pitcherCandidates(home).first;
    check(!game.pitcherCandidates(home).contains(starter), 'Starter listed');
    for (var i = 0; i < 3; i++) {
      game.step();
    }
    final sub = game.substitutePitcher(home, reliever);
    equal(sub.outPlayerId, starter);
    equal(sub.beforePlateAppearance, game.state.plateAppearances + 1);
    game.playToEnd();
    for (final log in game.logs.where((l) => l.isTop)) {
      equal(log.pitcherId, log.number <= 3 ? starter : reliever);
    }
    throws(() => game.substitutePitcher(home, starter));
  });
  test('a pitcher must face one batter before being replaced', () {
    final game = engine(13);
    final home = ids[1], away = ids[0];
    check(!game.canSubstitutePitcher(home), 'Starter has faced nobody');
    throws(() =>
        game.substitutePitcher(home, game.pitcherCandidates(home).first));
    game.step();
    check(game.canSubstitutePitcher(home), 'Starter faced a batter');
    check(!game.canSubstitutePitcher(away), 'Away starter has not pitched');
    game.substitutePitcher(home, game.pitcherCandidates(home).first);
    check(!game.canSubstitutePitcher(home), 'Reliever has faced nobody');
    throws(() =>
        game.substitutePitcher(home, game.pitcherCandidates(home).first));
    game.step();
    check(game.canSubstitutePitcher(home), 'Reliever faced a batter');
  });
  test('baserunning draws are logged and the same seed replays them', () {
    final a = engine(21)..playToEnd();
    final b = engine(21)..playToEnd();
    equal(a.toJson(), b.toJson());
    check(a.logs.any((l) => l.transition.draws.isNotEmpty),
        'Expected situational base running');
    final json = a.toJson();
    equal(json['max_innings'], 11);
    equal((json['baserunning_rates'] as Map)['double_play'], 0.18);
  });
  test('pinch hitter keeps the batting slot; replaced batter cannot return',
      () {
    final game = engine(8);
    final away = ids[0];
    final original = game.nextBatterFor(away);
    final pinch = game.pinchHitterCandidates(away).first;
    final sub = game.pinchHit(away, pinch);
    equal(sub.battingOrder, 1);
    equal(game.battingOrderFor(away).first, pinch);
    game.playToEnd();
    final awayLogs = game.logs.where((l) => l.isTop).toList();
    for (var i = 0; i < awayLogs.length; i += 9) {
      equal(awayLogs[i].batterId, pinch);
    }
    check(!awayLogs.any((l) => l.batterId == original), 'Original returned');
    throws(() => game.pinchHit(away, original));
  });
  test('reject ineligible substitutes and changes after the game', () {
    final game = engine(9);
    final away = ids[0], home = ids[1];
    throws(() => game.substitutePitcher(away, game.pitcherFor(home)));
    throws(() => game.pinchHit(away, game.battingOrderFor(away)[3]));
    throws(() => game.pinchHit(away, game.pinchHitterCandidates(home).first));
    throws(() => game.substitutePitcher('unknown', 'kbo:player:0'));
    game.playToEnd();
    throws(() => game.substitutePitcher(home, game.pitcherCandidates(home).first));
  });
  test('substitutions are logged and replay identically', () {
    GameEngine play() {
      final g = engine(10);
      for (var i = 0; i < 20; i++) {
        g.step();
      }
      g.substitutePitcher(ids[0], g.pitcherCandidates(ids[0]).first);
      g.pinchHit(ids[1], g.pinchHitterCandidates(ids[1]).last);
      return g..playToEnd();
    }

    final a = play(), b = play();
    equal(a.toJson(), b.toJson());
    equal((a.toJson()['substitutions'] as List).length, 2);
  });
  test('chosen starting pitchers pitch from the first plate appearance', () {
    final away = ids[0], home = ids[1];
    final auto = dataset.lineups[home]!.pitcherId;
    final candidates = GameEngine.starterCandidates(dataset, home);
    check(candidates.contains(auto), 'Automatic starter must be a candidate');
    final chosen = candidates.firstWhere((id) => id != auto);
    final game = GameEngine(
      dataset: dataset,
      awayTeamId: away,
      homeTeamId: home,
      seed: 11,
      gameId: 'starter-11',
      startingPitchers: {home: chosen},
    )..playToEnd();
    for (final log in game.logs.where((l) => l.isTop)) {
      equal(log.pitcherId, chosen);
    }
    equal(game.startingPitcherFor(home), chosen);
    equal(game.startingPitcherFor(away), dataset.lineups[away]!.pitcherId);
    equal((game.toJson()['starting_pitchers'] as Map)[home], chosen);
    check(game.substitutions.isEmpty, 'A chosen starter is not a substitution');
    // 바뀐 자동 선발은 교체 후보로 남는다 (경기에 나오지 않았으므로).
    final g2 = GameEngine(dataset: dataset, awayTeamId: away, homeTeamId: home, seed: 12, startingPitchers: {home: chosen});
    check(g2.pitcherCandidates(home).contains(auto), 'Unused starter should stay in the bullpen');
  });
  test('reject ineligible starting pitchers', () {
    final away = ids[0], home = ids[1];
    GameEngine make(Map<String, String> sp) =>
        GameEngine(dataset: dataset, awayTeamId: away, homeTeamId: home, seed: 1, startingPitchers: sp);
    throws(() => make({home: dataset.lineups[home]!.battingOrder.first.playerId}));
    throws(() => make({home: dataset.lineups[away]!.pitcherId}));
    throws(() => make({'unknown': dataset.lineups[home]!.pitcherId}));
  });
  test('custom batting orders bat in that order and survive a checkpoint', () {
    final away = ids[6], home = ids[7];
    final auto = dataset.lineups[home]!.battingOrder.map((s) => s.playerId).toList();
    final bench = GameEngine.batterCandidates(dataset, home).firstWhere((id) => !auto.contains(id));
    final custom = [...auto.reversed]..[0] = bench;
    final game = GameEngine(
      dataset: dataset, awayTeamId: away, homeTeamId: home, seed: 31, gameId: 'order-31',
      battingOrders: {home: custom},
    );
    equal(game.battingOrderFor(home), custom);
    game.playToEnd();
    final homeBatters = game.logs.where((l) => !l.isTop).map((l) => l.batterId).take(9).toList();
    equal(homeBatters, custom.take(homeBatters.length).toList());
    check(!game.pinchHitterCandidates(home).contains(bench), 'A starting batter is not on the bench');
    final restored = GameEngine.restore(dataset, jsonDecode(jsonEncode(game.toCheckpoint())) as Map<String, dynamic>);
    equal(restored.toJson(), game.toJson());
    // 예전 체크포인트(타순 없음)도 자동 타순으로 되살린다.
    final old = GameEngine(dataset: dataset, awayTeamId: away, homeTeamId: home, seed: 32, gameId: 'order-32');
    old.step();
    final cp = old.toCheckpoint()..remove('batting_orders');
    equal(GameEngine.restore(dataset, cp).state.toJson(), old.state.toJson());
  });
  test('reject invalid batting orders', () {
    final away = ids[6], home = ids[7];
    final auto = dataset.lineups[home]!.battingOrder.map((s) => s.playerId).toList();
    GameEngine make(List<String> order) =>
        GameEngine(dataset: dataset, awayTeamId: away, homeTeamId: home, seed: 1, battingOrders: {home: order});
    throws(() => make(auto.take(8).toList()));
    throws(() => make([...auto.take(8), auto.first]));
    throws(() => make([...auto.take(8), dataset.lineups[away]!.battingOrder.first.playerId]));
    throws(() => make([...auto.take(8), dataset.lineups[home]!.pitcherId]));
  });
  test('checkpoint restores a game mid-way and finishes identically', () {
    final away = ids[2], home = ids[3];
    GameEngine make() => GameEngine(
        dataset: dataset, awayTeamId: away, homeTeamId: home, seed: 2026, gameId: 'cp-1');
    final original = make();
    for (var i = 0; i < 4; i++) {
      original.step();
    }
    original.substitutePitcher(home, original.pitcherCandidates(home).first);
    for (var i = 0; i < 20 && !original.state.isFinished; i++) {
      original.step();
    }
    original.pinchHit(away, original.pinchHitterCandidates(away).first);
    // Round-trip through JSON text, as the app stores it.
    final checkpoint = jsonDecode(jsonEncode(original.toCheckpoint())) as Map<String, dynamic>;
    final restored = GameEngine.restore(dataset, checkpoint);
    equal(restored.state.toJson(), original.state.toJson());
    equal(restored.substitutions.map((s) => s.toJson()).toList(),
        original.substitutions.map((s) => s.toJson()).toList());
    equal(restored.battingOrderFor(away), original.battingOrderFor(away));
    equal(restored.pitcherFor(home), original.pitcherFor(home));
    original.playToEnd();
    restored.playToEnd();
    equal(restored.toJson(), original.toJson());
  });
  test('checkpoint restores new and finished games', () {
    final away = ids[4], home = ids[5];
    final fresh = GameEngine(dataset: dataset, awayTeamId: away, homeTeamId: home, seed: 9, gameId: 'cp-2');
    final restoredFresh = GameEngine.restore(dataset, fresh.toCheckpoint());
    equal(restoredFresh.state.plateAppearances, 0);
    fresh.playToEnd();
    final restoredDone = GameEngine.restore(dataset, fresh.toCheckpoint());
    check(restoredDone.state.isFinished, 'Finished game should restore finished');
    equal(restoredDone.toJson(), fresh.toJson());
  });
  test('checkpoint rejects other versions and tampered state', () {
    final away = ids[0], home = ids[1];
    final game = GameEngine(dataset: dataset, awayTeamId: away, homeTeamId: home, seed: 5, gameId: 'cp-3');
    for (var i = 0; i < 10; i++) {
      game.step();
    }
    Map<String, dynamic> cp() => jsonDecode(jsonEncode(game.toCheckpoint())) as Map<String, dynamic>;
    void rejects(void Function(Map<String, dynamic>) tamper) {
      final c = cp();
      tamper(c);
      var formatError = false;
      try {
        GameEngine.restore(dataset, c);
      } on FormatException {
        formatError = true;
      }
      check(formatError, 'Expected FormatException');
    }

    rejects((c) => c['engine_version'] = '1.1.0');
    rejects((c) => c['data_version'] = 'other');
    rejects((c) => c['format'] = 'x');
    rejects((c) => c['random_state'] = 1);
    rejects((c) => c['seed'] = 6);
    rejects((c) => (c['state'] as Map)['away_score'] = 99);
    rejects((c) => c['plate_appearances'] = 'ten');
    rejects((c) => c['substitutions'] = [
          {'kind': 'pitcher', 'team_id': home, 'out_player_id': 'x', 'in_player_id': 'y', 'before_plate_appearance': 3}
        ]);
  });
  test('spreadSeeds: deterministic, distinct, in range, not consecutive', () {
    final a = spreadSeeds(500), b = spreadSeeds(500);
    equal(a, b);
    check(a.toSet().length == 500, 'Duplicate seeds');
    check(a.every((s) => s >= 0 && s <= 2147483645), 'Seed out of range');
    check(
        spreadSeeds(500, masterSeed: 1).toSet().intersection(a.toSet()).length <
            5,
        'Different master seeds should give different lists');
    // Small seeds open with a strikeout draw; spread seeds must not cluster.
    check(a.where((s) => s < 1000000).length < 5, 'Seeds cluster near 0');
  });
  test('batch summary totals agree with the individual games', () {
    final played = <GameEngine>[];
    final matchups = allMatchups(dataset).take(6).toList();
    final batch = simulateBatch(dataset, matchups, 5,
        onGame: played.add, masterSeed: 99);
    equal(batch.games, 30);
    equal(played.map((g) => g.seed).toSet().length, 30);
    final runs = played.fold<int>(
        0, (n, g) => n + g.state.awayScore + g.state.homeScore);
    equal(batch.league.runs, runs);
    equal(batch.league.runsAllowed, runs);
    equal(batch.league.plateAppearances,
        played.fold<int>(0, (n, g) => n + g.logs.length));
    equal(batch.league.events.reduce((a, b) => a + b),
        batch.league.plateAppearances);
    equal(batch.league.wins, batch.league.losses);
    equal(batch.league.wins + batch.league.losses + batch.league.ties, 60);
    equal(batch.homeWins + batch.awayWins + batch.ties, 30);
    equal(batch.teamRunsHistogram.values.reduce((a, b) => a + b), 60);
    equal(batch.teams.values.fold<int>(0, (n, t) => n + t.games), 60);
    // The same master seed reproduces the batch exactly.
    final again = simulateBatch(dataset, matchups, 5, masterSeed: 99);
    equal(again.toJson(), batch.toJson());
  });
  test('1,000 games of one matchup: every game valid, sampling unbiased', () {
    final teamIds = dataset.teams.keys.toList();
    var bad = 0;
    final batch = simulateBatch(dataset, [(teamIds[0], teamIds[1])], 1000,
        onGame: (g) {
      final s = g.state;
      final tie = s.awayScore == s.homeScore;
      if (!s.isFinished ||
          s.inning < 9 ||
          s.inning > maxInnings ||
          (tie && (s.inning != maxInnings || s.end != GameEnd.tie)) ||
          (!tie && g.winnerTeamId == null) ||
          s.awayInnings.whereType<int>().fold<int>(0, (a, b) => a + b) !=
              s.awayScore ||
          s.homeInnings.whereType<int>().fold<int>(0, (a, b) => a + b) !=
              s.homeScore) {
        bad++;
      }
    });
    equal([batch.games, bad], [1000, 0]);
    final league = batch.league;
    for (final event in PlateOutcome.values) {
      final n = league.plateAppearances;
      final expected = league.expectedEvents[event.index] / n;
      final se = math.sqrt(expected * (1 - expected) / n);
      final z = (league.rate(event) - expected) / se;
      check(z.abs() < 4, '${event.key}: sampled vs expected z=$z');
    }
  });
  test('wilson interval and pearson helpers', () {
    final (low, high) = wilsonInterval(50, 100);
    check((low - 0.4038).abs() < 1e-3 && (high - 0.5962).abs() < 1e-3,
        'Wilson 50/100: $low..$high');
    check((pearson([1, 2, 3], [2, 4, 6])! - 1).abs() < 1e-12, 'r=1');
    check((pearson([1, 2, 3], [3, 2, 1])! + 1).abs() < 1e-12, 'r=-1');
    check(pearson([1, 1, 1], [1, 2, 3]) == null, 'No variance');
    throws(() => wilsonInterval(0, 0));
  });
  test('league-average baseline is deterministic and rises with 2.1.0 rules',
      () {
    final a = leagueAverageRunsPerNine(raw, rates200, halfInnings: 20000);
    final b = leagueAverageRunsPerNine(raw, rates200, halfInnings: 20000);
    final c = leagueAverageRunsPerNine(raw, GameEngine.defaultBaserunning,
        halfInnings: 20000);
    equal(a, b);
    check(c > a, '2.1.0 should not score less: $a vs $c');
    check(a > 3 && a < 6, 'Implausible runs per nine: $a');
  });
  test('scaleOnBase scales on-base events only and stays normalized', () {
    final p = EventProbabilities.fromJson(
        profile([0.2, 0.1, 0.0, 0.15, 0.05, 0.0, 0.0, 0.5]));
    final up = p.scaleOnBase(2);
    // On-base 0.3 -> 0.6, outs 0.7: total 1.3.
    final expected = [0.2, 0.2, 0.0, 0.3, 0.1, 0.0, 0.0, 0.5]
        .map((v) => v / 1.3)
        .toList();
    for (var i = 0; i < 8; i++) {
      check((up.values[i] - expected[i]).abs() < 1e-12, 'event $i');
    }
    check((up.values.fold(0.0, (a, b) => a + b) - 1).abs() < 1e-12, 'sum');
    equal(p.scaleOnBase(1).values, p.values);
    for (final bad in [0.0, -1.0, double.nan, double.infinity]) {
      throws(() => p.scaleOnBase(bad));
    }
  });
  test('team strength: calibrated for this dataset, neutral for others', () {
    final table = TeamStrengthTable.forDataset(dataset);
    equal(table.dataVersion, dataset.dataVersion);
    equal(table.teams.keys.toList()..sort(), dataset.teams.keys.toList()..sort());
    for (final s in table.teams.values) {
      check(s.offense > 0.7 && s.offense < 1.4, 'offense ${s.offense}');
      check(s.defense > 0.7 && s.defense < 1.4, 'defense ${s.defense}');
    }
    final other = Map<String, dynamic>.from(raw)
      ..['data_version'] = 'other-version';
    check(
        identical(TeamStrengthTable.forDataset(SeasonDataset.fromJson(other)),
            TeamStrengthTable.neutral),
        'Other data versions must not reuse the fitted table');
    // Default games use the table; the multiplier is offense / defense.
    final game = engine(11);
    final away = game.awayTeamId, home = game.homeTeamId;
    final log = game.step();
    final base = EventProbabilities.matchup(
      dataset.players[log.batterId]!.batting!,
      dataset.players[log.pitcherId]!.pitching!,
    ).scaleOnBase(table.of(away).offense / table.of(home).defense);
    equal(log.probabilities.values, base.values);
    equal(game.toJson()['team_strength'][away], table.of(away).toJson());
  });
  test('stronger offense scores more over many games', () {
    final a = ids[0], b = ids[1];
    TeamStrengthTable boosted(double offense) => TeamStrengthTable(
        dataset.dataVersion, {a: TeamStrength(offense, 1)});
    final weak = simulateBatch(dataset, [(a, b)], 300,
        teamStrength: boosted(0.9));
    final strong = simulateBatch(dataset, [(a, b)], 300,
        teamStrength: boosted(1.1));
    check(strong.teams[a]!.runsPerGame > weak.teams[a]!.runsPerGame + 0.3,
        '${weak.teams[a]!.runsPerGame} vs ${strong.teams[a]!.runsPerGame}');
  });
  stdout.writeln('\n$passed passed, ${failures.length} failed');
  // Optional positional arguments: dataset path, report output path.
  if (args.length > 1) {
    final report = File(args[1]);
    report.parent.createSync(recursive: true);
    report.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert({
          'engine_version': GameEngine.version,
          'data_version': dataset.dataVersion,
          'dart_version': Platform.version,
          'dataset_path': datasetPath,
          'passed': passed,
          'failed': failures.length,
          'checks': checks,
          'scope':
              'Engine ${GameEngine.version} rules, batch simulation helpers '
                  'and real-data smoke tests.',
        })}\n');
  }
  if (failures.isNotEmpty) exitCode = 1;
}
