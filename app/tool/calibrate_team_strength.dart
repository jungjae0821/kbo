// 팀 전력 계수 보정 도구 (엔진 2.2.0).
//
// 앱과 같은 조건(자동 라인업·기본 선발·기록 기반 불펜 운용·자동 투수 교체)으로
// 90개 대진을 반복 실행하고, 팀별 공격·수비 계수를 고쳐 가며
//   - 시뮬 승률이 실제 2026 승률에 가깝게 (수비 계수)
//   - 팀 득점의 리그 대비 비율이 실제와 같게 (공격 계수)
// 맞춘다. 결과는 dart_engine/lib/src/team_strength_data.dart 와 보고서 JSON으로 저장한다.
//
// 실행 (app/ 에서):
//   dart run tool/calibrate_team_strength.dart [--iterations 12] [--fit-games 100]
//       [--check-games 300] [--write] [--report ../outputs/team_strength_calibration_report.json]
// --write 없이 실행하면 계수 파일은 건드리지 않고 결과만 출력한다.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:kbo_app/data/app_data.dart';
import 'package:kbo_app/state/auto_bullpen.dart';
import 'package:kbo_engine/kbo_engine.dart';

const datasetPath = 'assets/data/season_dataset.json';
const strengthFile = '../dart_engine/lib/src/team_strength_data.dart';

void main(List<String> args) {
  final options = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--write') {
      options['--write'] = 'true';
    } else if (args[i].startsWith('--') && i + 1 < args.length) {
      options[args[i]] = args[++i];
    } else {
      stderr.writeln('알 수 없는 옵션: ${args[i]}');
      exitCode = 64;
      return;
    }
  }
  final iterations = int.parse(options['--iterations'] ?? '12');
  final fitGames = int.parse(options['--fit-games'] ?? '100');
  final checkGames = int.parse(options['--check-games'] ?? '300');
  final reportPath = options['--report'];

  final source = File(datasetPath).readAsStringSync(encoding: utf8);
  final raw = jsonDecode(source) as Map<String, dynamic>;
  final data = AppData.parse(source);
  final ids = data.season.teams.keys.toList();
  final real = _realTeams(raw);
  final realMeanRuns = _mean([for (final id in ids) real[id]!.runsPerGame]);
  final watch = Stopwatch()..start();

  // 시작점: 계수 없음(엔진 2.1.0과 같은 확률).
  final offense = {for (final id in ids) id: 1.0};
  final defense = {for (final id in ids) id: 1.0};
  TeamStrengthTable table() => TeamStrengthTable(data.season.dataVersion, {
        for (final id in ids) id: TeamStrength(offense[id]!, defense[id]!),
      });

  final history = <Map<String, dynamic>>[];
  for (var round = 0; round < iterations; round++) {
    // 같은 seed 목록을 계속 써서(공통 난수) 계수 변화만 비교한다. 검증은 새 seed로 한다.
    final result = simulateApp(data, table(), fitGames, masterSeed: 20261208);
    final simMeanRuns = _mean([for (final id in ids) result.teams[id]!.runsPerGame]);
    var winError = 0.0;
    for (final id in ids) {
      final sim = result.teams[id]!;
      final relReal = real[id]!.runsPerGame / realMeanRuns;
      final relSim = sim.runsPerGame / simMeanRuns;
      offense[id] = offense[id]! * math.pow(relReal / relSim, 0.6);
      final diff = real[id]!.winPercentage - sim.winPercentage!;
      defense[id] = defense[id]! * math.exp(0.9 * diff);
      winError += diff.abs();
    }
    _normalize(offense);
    _normalize(defense);
    history.add({
      'round': round + 1,
      'mean_abs_win_error': winError / ids.length,
    });
    stdout.writeln('보정 ${round + 1}/$iterations: 승률 평균 오차 '
        '${(winError / ids.length * 100).toStringAsFixed(2)}%p');
  }

  // 새 seed로 보정 전(계수 없음)과 보정 후를 비교한다.
  final before = simulateApp(data, TeamStrengthTable.neutral, checkGames, masterSeed: 20261209);
  final after = simulateApp(data, table(), checkGames, masterSeed: 20261209);
  watch.stop();

  final report = {
    'generated_on': DateTime.now().toIso8601String().substring(0, 10),
    'engine_version': GameEngine.version,
    'data_version': data.season.dataVersion,
    'command': 'dart run tool/calibrate_team_strength.dart ${args.join(' ')}'.trim(),
    'seconds': watch.elapsedMilliseconds / 1000,
    'setup': {
      'conditions': 'app conditions: automatic lineup and starter, suggested '
          'bullpen plan and automatic pitching changes for both teams '
          '(autoPitchingChange), no user substitutions',
      'fit': '$iterations rounds x 90 matchups x $fitGames games, common seeds '
          '(master 20261208); defense factor follows the real win percentage, '
          'offense factor follows each team\'s share of league runs',
      'check': '90 matchups x $checkGames games with new seeds (master 20261209)',
      'adjustment': 'on-base events (walk, HBP, 1B, 2B, 3B, HR) x '
          'offense(batting team) / defense(fielding team), then normalized',
    },
    'fit_history': history,
    'team_strength': table().toJson(),
    'before': _summary(before, real, ids, data),
    'after': _summary(after, real, ids, data),
  };
  _print(report);
  if (reportPath != null) {
    File(reportPath)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(report)}\n', encoding: utf8);
    stdout.writeln('보고서: $reportPath');
  }
  if (options['--write'] == 'true') {
    File(strengthFile).writeAsStringSync(_dartTable(table(), data), encoding: utf8);
    stdout.writeln('계수 파일: $strengthFile');
  }
}

/// 앱의 경기 화면처럼 타석 전후로 두 팀의 자동 투수 교체를 부르며 끝까지 진행한다.
GameEngine playAppGame(AppData data, String away, String home, int seed, TeamStrengthTable table) {
  final engine = GameEngine(
    dataset: data.season,
    awayTeamId: away,
    homeTeamId: home,
    seed: seed,
    gameId: 'calibrate-$away-$home-$seed',
    teamStrength: table,
  );
  final plans = {
    for (final t in [away, home]) t: BullpenPlan.suggested(data, t, engine.startingPitcherFor(t)),
  };
  void auto() {
    for (final t in [away, home]) {
      autoPitchingChange(engine, data, t, plan: plans[t]);
    }
  }

  while (!engine.state.isFinished) {
    auto();
    engine.step();
    auto();
  }
  return engine;
}

BatchSummary simulateApp(AppData data, TeamStrengthTable table, int gamesPerMatchup, {required int masterSeed}) {
  final summary = BatchSummary(data.season);
  final matchups = allMatchups(data.season);
  final seeds = spreadSeeds(matchups.length * gamesPerMatchup, masterSeed: masterSeed);
  var next = 0;
  for (final (away, home) in matchups) {
    for (var i = 0; i < gamesPerMatchup; i++) {
      summary.add(playAppGame(data, away, home, seeds[next++], table));
    }
  }
  return summary;
}

class _RealTeam {
  _RealTeam(this.wins, this.losses, this.ties, this.runs, this.allowed, this.games);
  final int wins, losses, ties, runs, allowed, games;
  double get winPercentage => wins / (wins + losses);
  double get runsPerGame => runs / games;
  double get allowedPerGame => allowed / games;
}

Map<String, _RealTeam> _realTeams(Map<String, dynamic> raw) => {
      for (final t in (raw['teams'] as List).cast<Map<String, dynamic>>())
        t['team_id'] as String: _RealTeam(
          t['wins'] as int,
          t['losses'] as int,
          t['ties'] as int,
          t['runs_scored'] as int,
          t['runs_allowed'] as int,
          t['games'] as int,
        ),
    };

double _mean(List<double> xs) => xs.reduce((a, b) => a + b) / xs.length;

/// 기하평균을 1로 맞춰 리그 전체 득점 수준은 그대로 둔다.
void _normalize(Map<String, double> factors) {
  final logMean = _mean([for (final v in factors.values) math.log(v)]);
  for (final k in factors.keys) {
    factors[k] = factors[k]! / math.exp(logMean);
  }
}

Map<String, dynamic> _summary(BatchSummary s, Map<String, _RealTeam> real, List<String> ids, AppData data) {
  final simWin = <double>[], realWin = <double>[], simRuns = <double>[], realRuns = <double>[];
  var absError = 0.0, maxError = 0.0;
  final rows = <Map<String, dynamic>>[];
  for (final id in ids) {
    final sim = s.teams[id]!, r = real[id]!;
    simWin.add(sim.winPercentage!);
    realWin.add(r.winPercentage);
    simRuns.add(sim.runsPerGame);
    realRuns.add(r.runsPerGame);
    final error = sim.winPercentage! - r.winPercentage;
    absError += error.abs();
    maxError = math.max(maxError, error.abs());
    rows.add({
      'team_id': id,
      'team_name': data.season.teams[id]!.name,
      'simulated_win_percentage': sim.winPercentage,
      'real_win_percentage': r.winPercentage,
      'win_percentage_error': error,
      'simulated_runs_per_game': sim.runsPerGame,
      'real_runs_per_game': r.runsPerGame,
      'simulated_runs_allowed_per_game': sim.runsAllowed / sim.games,
      'real_runs_allowed_per_game': r.allowedPerGame,
      'simulated_wins': sim.wins,
      'simulated_losses': sim.losses,
      'simulated_ties': sim.ties,
    });
  }
  List<double> spread(List<double> xs) => [xs.reduce(math.min), xs.reduce(math.max)];
  return {
    'games': s.games,
    'win_percentage_correlation': pearson(simWin, realWin),
    'runs_per_game_correlation': pearson(simRuns, realRuns),
    'mean_abs_win_error': absError / ids.length,
    'max_abs_win_error': maxError,
    'simulated_win_range': spread(simWin),
    'real_win_range': spread(realWin),
    'league': s.toJson()..remove('team_runs_histogram'),
    'teams': rows,
  };
}

String _pct(num v) => '${(v * 100).toStringAsFixed(1)}%';

void _print(Map<String, dynamic> report) {
  for (final phase in ['before', 'after']) {
    final s = report[phase] as Map<String, dynamic>;
    final league = s['league'] as Map<String, dynamic>;
    stdout.writeln('\n== ${phase == 'before' ? '보정 전(계수 없음)' : '보정 후'} ${s['games']}경기 ==');
    stdout.writeln('승률 상관 ${(s['win_percentage_correlation'] as double).toStringAsFixed(3)}, '
        '평균 오차 ${_pct(s['mean_abs_win_error'])}p, 최대 오차 ${_pct(s['max_abs_win_error'])}p, '
        '팀당 득점 ${((league['team_runs_per_game'] as Map)['mean'] as double).toStringAsFixed(2)}, '
        '무승부 ${_pct(league['tie_rate'])}, 홈 승률 ${_pct(league['home_win_percentage_excluding_ties'])}');
    for (final row in (s['teams'] as List).cast<Map<String, dynamic>>()) {
      stdout.writeln('  ${(row['team_name'] as String).padRight(8)} 시뮬 ${_pct(row['simulated_win_percentage'])} '
          '| 실제 ${_pct(row['real_win_percentage'])}  득점 '
          '${(row['simulated_runs_per_game'] as double).toStringAsFixed(2)} 실점 '
          '${(row['simulated_runs_allowed_per_game'] as double).toStringAsFixed(2)}');
    }
  }
  final teams = ((report['team_strength'] as Map)['teams'] as Map).cast<String, dynamic>();
  stdout.writeln('\n계수:');
  for (final e in teams.entries) {
    final v = (e.value as Map).cast<String, double>();
    stdout.writeln('  ${e.key} 공격 ${v['offense']!.toStringAsFixed(3)} 수비 ${v['defense']!.toStringAsFixed(3)}');
  }
  stdout.writeln('소요 ${report['seconds']}초');
}

String _dartTable(TeamStrengthTable table, AppData data) {
  final b = StringBuffer()
    ..writeln('// Generated by app/tool/calibrate_team_strength.dart. Do not edit by hand.')
    ..writeln('// Fitted under app conditions so simulated team records follow the real')
    ..writeln('// ${data.year} season. See outputs/team_strength_calibration_report.json.')
    ..writeln("import 'team_strength.dart';")
    ..writeln()
    ..writeln("const calibratedTeamStrength = TeamStrengthTable('${table.dataVersion}', {");
  for (final e in table.teams.entries) {
    b.writeln("  '${e.key}': TeamStrength(${e.value.offense.toStringAsFixed(4)}, "
        '${e.value.defense.toStringAsFixed(4)}), // ${data.season.teams[e.key]!.name}');
  }
  b.writeln('});');
  return b.toString();
}
