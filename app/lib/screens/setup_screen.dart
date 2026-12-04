import 'dart:math';

import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../data/app_data.dart';
import '../state/auto_bullpen.dart';
import '../state/game_setup.dart';
import '../state/labels.dart';
import '../state/record_book.dart';
import '../theme/kbo_theme.dart';
import '../widgets/frame.dart';
import '../widgets/player_sheet.dart';
import '../widgets/team_images.dart';
import 'game_screen.dart';

/// 시뮬레이션 준비: ① 두 팀 → ② 선발투수 → ③ 불펜 → ④ 라인업 → ⑤ 승리 예측(또는 예측 없이) → 경기 시작.
/// 한 화면 안에서 단계를 넘긴다 (초안 확정 구조 2).
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, this.initial});

  /// 다시하기로 들어오면 직전 설정. 이때는 두 팀이 정해져 있어 선발 단계부터 연다.
  final GameSetup? initial;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

enum _Step { teams, starters, bullpen, lineup, predict }

extension on _Step {
  String get label => switch (this) {
        _Step.teams => '두 팀',
        _Step.starters => '선발',
        _Step.bullpen => '불펜',
        _Step.lineup => '라인업',
        _Step.predict => '예측',
      };
}

class _SetupScreenState extends State<SetupScreen> {
  late final GameSetup _setup = widget.initial ?? GameSetup();
  late _Step _step = widget.initial?.hasTeams == true ? _Step.starters : _Step.teams;

  /// 라인업·불펜 단계에서 보고 있는 팀.
  bool _lineupHome = false;
  bool _bullpenHome = false;

  AppData get _data => AppScope.of(context).data.data!;

  bool get _canNext => switch (_step) {
        _Step.teams => _setup.hasTeams,
        _Step.starters || _Step.bullpen || _Step.lineup => true,
        _Step.predict => _setup.hasPrediction,
      };

  void _back() {
    if (_step == _Step.teams) {
      Navigator.of(context).maybePop();
    } else {
      setState(() => _step = _Step.values[_step.index - 1]);
    }
  }

  void _next() {
    if (_step == _Step.predict) {
      _start();
    } else {
      setState(() => _step = _Step.values[_step.index + 1]);
    }
  }

  Future<void> _start() async {
    final data = _data;
    final predicted = _setup.predictedWinnerId;
    if (predicted == null) {
      _launch(data, null);
      return;
    }
    final winner = data.team(predicted);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(keepAll('${winner.name} 승리로 확정할까요?')),
        content: Text(keepAll('확정하면 경기가 끝날 때까지 바꿀 수 없습니다. 맞히면 ${RecordBook.pointsPerHit}점을 받습니다.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('다시 고르기')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('확정하고 시작')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _launch(data, predicted);
  }

  void _launch(AppData data, String? predicted) {
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => GameScreen(
        awayId: _setup.awayId!,
        homeId: _setup.homeId!,
        predictedWinnerId: predicted,
        seed: Random().nextInt(2147483645),
        startingPitchers: _setup.startingPitchers,
        battingOrders: _setup.battingOrders(data),
        bullpens: _setup.bullpenPlans(data),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;

    final Widget body = switch (_step) {
      _Step.teams => _TeamsStep(setup: _setup, data: data, onChanged: () => setState(() {})),
      _Step.starters => _StartersStep(setup: _setup, data: data, onChanged: () => setState(() {})),
      _Step.bullpen => _BullpenStep(
          setup: _setup,
          data: data,
          home: _bullpenHome,
          onSide: (home) => setState(() => _bullpenHome = home),
          onChanged: () => setState(() {}),
        ),
      _Step.lineup => _LineupStep(
          setup: _setup,
          data: data,
          home: _lineupHome,
          onSide: (home) => setState(() => _lineupHome = home),
          onChanged: () => setState(() {}),
        ),
      _Step.predict => _PredictStep(setup: _setup, data: data, onChanged: () => setState(() {})),
    };

    return PopScope(
      canPop: _step == _Step.teams,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AppFrame(
        band: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BandTitle(title: '시뮬레이션 준비', back: true, onBack: _back),
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: _StepStrip(current: _step),
            ),
          ],
        ),
        body: body,
        dock: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton(
              onPressed: _canNext ? _next : null,
              child: Text(switch (_step) {
                _Step.teams => _setup.hasTeams ? '선발투수 고르기' : '두 팀을 고르세요',
                _Step.starters => '불펜 정하기',
                _Step.bullpen => '라인업 확인',
                _Step.lineup => '승리 팀 예측',
                _Step.predict => _setup.watchOnly
                    ? '예측 없이 경기 시작'
                    : _setup.predictedWinnerId == null
                        ? '이길 팀을 고르세요'
                        : '${data.team(_setup.predictedWinnerId!).shortName} 승리로 경기 시작',
              }),
            ),
          ],
        ),
      ),
    );
  }
}

/// 띠 아래 줄의 단계 표시. 실제 순서가 있는 흐름이라 번호를 쓴다.
class _StepStrip extends StatelessWidget {
  const _StepStrip({required this.current});
  final _Step current;

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: '${_Step.values.length}단계 중 ${current.index + 1}단계, ${current.label}',
      excludeSemantics: true,
      child: Row(
        children: [
          for (final s in _Step.values) ...[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${s.index + 1} ${s.label}',
                    style: text.labelMedium!.copyWith(
                      color: s == current ? k.onBand : k.bandSub,
                      fontWeight: s == current ? FontWeight.w700 : FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                  ),
                ],
              ),
            ),
            if (s != _Step.predict) const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

/// 고르는 줄: 고르면 남색 면 + 흰 글자 (자홍은 주 버튼에만).
class _PickTile extends StatelessWidget {
  const _PickTile({
    required this.child,
    required this.selected,
    required this.onTap,
    this.semanticsLabel,
    this.radio = false,
    this.minHeight = 52,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  });

  final Widget child;
  final bool selected;
  final VoidCallback? onTap;
  final String? semanticsLabel;
  final bool radio;
  final double minHeight;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    return Semantics(
      button: !radio,
      inMutuallyExclusiveGroup: radio,
      checked: radio ? selected : null,
      selected: radio ? null : selected,
      label: semanticsLabel,
      excludeSemantics: semanticsLabel != null,
      child: Material(
        color: selected ? k.band : k.stripe,
        borderRadius: BorderRadius.circular(cardRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(cardRadius),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: padding,
              child: DefaultTextStyle.merge(style: TextStyle(color: selected ? k.onBand : k.ink), child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// ① 두 팀: 위 원정·홈 칸, 아래 10개 팀. 비어 있는 칸부터 채우고, 고른 칸을 누르면 비운다.
class _TeamsStep extends StatelessWidget {
  const _TeamsStep({required this.setup, required this.data, required this.onChanged});

  final GameSetup setup;
  final AppData data;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    final text = Theme.of(context).textTheme;
    final teams = [...data.teams]..sort((a, b) => b.winRate.compareTo(a.winRate));

    void tapTeam(TeamSummary t) {
      if (setup.awayId == t.id) {
        setup.setTeams(null, setup.homeId);
      } else if (setup.homeId == t.id) {
        setup.setTeams(setup.awayId, null);
      } else if (setup.awayId == null) {
        setup.setTeams(t.id, setup.homeId);
      } else if (setup.homeId == null) {
        setup.setTeams(setup.awayId, t.id);
      } else {
        // 둘 다 찼으면 홈을 바꾼다.
        setup.setTeams(setup.awayId, t.id);
      }
      onChanged();
    }

    Widget slot(String side, String? id, VoidCallback clear) {
      final t = id == null ? null : data.team(id);
      return Expanded(
        child: _PickTile(
          selected: t != null,
          onTap: t == null ? null : clear,
          minHeight: 64,
          semanticsLabel: t == null ? '$side 비어 있음' : '$side ${t.name}, 누르면 비움',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(side, style: text.bodySmall!.copyWith(color: t == null ? k.inkSub : k.onBand)),
              Text(t?.name ?? '-',
                  style: (t == null ? text.bodyMedium! : text.titleMedium!).copyWith(color: t == null ? k.inkSub : k.onBand),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              slot('원정', setup.awayId, () {
                setup.setTeams(null, setup.homeId);
                onChanged();
              }),
              const SizedBox(width: 8),
              slot('홈', setup.homeId, () {
                setup.setTeams(setup.awayId, null);
                onChanged();
              }),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                const cols = 2, gap = 6.0;
                final rows = (teams.length / cols).ceil();
                final h = ((box.maxHeight - gap * (rows - 1)) / rows).clamp(48.0, 60.0);
                return GridView.count(
                  crossAxisCount: cols,
                  mainAxisSpacing: gap,
                  crossAxisSpacing: gap,
                  childAspectRatio: (box.maxWidth - gap) / cols / h,
                  physics: const ClampingScrollPhysics(),
                  children: [
                    for (final t in teams)
                      _TeamButton(
                        team: t,
                        side: setup.awayId == t.id ? '원정' : (setup.homeId == t.id ? '홈' : null),
                        onTap: () => tapTeam(t),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TeamButton extends StatelessWidget {
  const _TeamButton({required this.team, required this.side, required this.onTap});

  final TeamSummary team;
  final String? side;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    final text = Theme.of(context).textTheme;
    final selected = side != null;
    return _PickTile(
      selected: selected,
      onTap: onTap,
      minHeight: 48,
      semanticsLabel: '${team.name}, ${team.wins}승 ${team.losses}패${selected ? ', $side팀으로 선택됨' : ''}',
      child: Row(
        children: [
          TeamLogo(team: team, size: 28),
          const SizedBox(width: 8),
          Expanded(child: Text(team.name, style: text.titleSmall!.copyWith(color: selected ? k.onBand : k.ink), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}

/// ② 선발투수: 팀마다 지금 선발과 시즌 기록, 바꾸기.
class _StartersStep extends StatelessWidget {
  const _StartersStep({required this.setup, required this.data, required this.onChanged});

  final GameSetup setup;
  final AppData data;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    final text = Theme.of(context).textTheme;

    Future<void> change(String teamId) async {
      final current = setup.starterOf(data, teamId);
      final chosen = await pickPlayer(
        context,
        title: '${data.team(teamId).shortName} 선발투수 고르기',
        candidateIds: [for (final id in GameSetup.starterCandidates(data, teamId)) if (id != current) id],
        data: data,
        pitcher: true,
      );
      if (chosen == null) return;
      setup.setStarter(data, teamId, chosen);
      onChanged();
    }

    Widget team(String side, String teamId) {
      final t = data.team(teamId);
      final p = data.player(setup.starterOf(data, teamId));
      final auto = data.season.lineups[teamId]!.pitcherId;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TeamLogo(team: t, size: 20),
                const SizedBox(width: 6),
                Text('$side ${t.name}', style: text.bodySmall!.copyWith(color: k.inkSub)),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PlayerPhoto(key: ValueKey(p.id), player: p, size: 64),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name, style: text.headlineSmall),
                      Text(keepAll(pitcherLine(p)), style: text.bodyMedium!.copyWith(color: k.inkSub)),
                      if (p.id != auto)
                        Text('자동 선발 ${data.player(auto).name} 대신', style: text.bodySmall!.copyWith(fontWeight: FontWeight.w700)),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero),
                          onPressed: () => change(teamId),
                          child: Text('${t.shortName} 선발 바꾸기'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final notices = {for (final id in [setup.awayId!, setup.homeId!]) data.season.teams[id]!.membershipNotice};
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      children: [
        team('원정', setup.awayId!),
        Divider(height: 28, color: k.stripe, thickness: 2),
        team('홈', setup.homeId!),
        const SizedBox(height: 14),
        for (final n in notices)
          if (n.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(keepAll(n), style: text.bodySmall!.copyWith(color: k.inkSub)),
            ),
      ],
    );
  }
}

/// ④ 라인업: 원정·홈을 바꿔 보며 타순 9명을 확인한다. 손잡이를 끌어 타순을 옮기고,
/// 줄을 누르면 벤치 타자로 교체, 수비 위치를 누르면 두 타자의 위치를 맞바꾼다.
/// 한 번이라도 손대면 되돌리기 전까지 "자동 라인업" 표시를 내린다.
class _LineupStep extends StatelessWidget {
  const _LineupStep({
    required this.setup,
    required this.data,
    required this.home,
    required this.onSide,
    required this.onChanged,
  });

  final GameSetup setup;
  final AppData data;
  final bool home;
  final ValueChanged<bool> onSide;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    final text = Theme.of(context).textTheme;
    final teamId = home ? setup.homeId! : setup.awayId!;
    final order = setup.orderOf(data, teamId);
    final auto = setup.isAutoOrder(data, teamId);

    String posOf(String id) => positionShortLabel(setup.positionOf(data, teamId, id));

    // 줄을 누르면 바로 벤치 타자 목록.
    Future<void> replace(int slot) async {
      final chosen = await pickPlayer(
        context,
        title: '$slot번 ${data.player(order[slot - 1]).name} 대신 칠 타자',
        note: '들어온 타자는 빠진 타자의 수비 위치(${posOf(order[slot - 1])})를 맡습니다.',
        candidateIds: setup.benchBatters(data, teamId),
        data: data,
        pitcher: false,
      );
      if (chosen == null) return;
      setup.replaceBatter(data, teamId, slot, chosen);
      onChanged();
    }

    // 수비 위치를 누르면 위치를 맞바꿀 타자 목록.
    Future<void> swapPosition(int slot) async {
      final id = order[slot - 1];
      final other = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (context) => _PositionSwapSheet(
          title: '${data.player(id).name}(${posOf(id)})와 수비 위치 바꾸기',
          options: [
            for (var i = 0; i < 9; i++)
              if (i != slot - 1) (order[i], '${i + 1}번 ${data.player(order[i]).name}', posOf(order[i])),
          ],
        ),
      );
      if (other == null) return;
      setup.swapPositions(data, teamId, id, other);
      onChanged();
    }

    Widget side(String label, bool isHome) {
      final t = data.team(isHome ? setup.homeId! : setup.awayId!);
      return Expanded(
        child: _PickTile(
          selected: home == isHome,
          radio: true,
          minHeight: 44,
          onTap: () => onSide(isHome),
          semanticsLabel: '$label ${t.name} 라인업 보기',
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            child: Text('$label ${t.shortName}',
                style: text.titleSmall!.copyWith(color: home == isHome ? k.onBand : k.ink)),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [side('원정', false), const SizedBox(width: 8), side('홈', true)]),
          SectionTitle(
            auto ? '자동 라인업' : '바꾼 라인업',
            padding: const EdgeInsets.fromLTRB(4, 8, 0, 0),
            // 버튼이 없을 때도 자리를 남겨 두어, 수정 순간 제목 줄 높이가 바뀌며 목록이 밀리지 않게 한다.
            trailing: Visibility(
              visible: !auto,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: TextButton(
                onPressed: () {
                  setup.resetOrder(teamId);
                  onChanged();
                },
                child: const Text('자동으로 되돌리기'),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
            child: Text('손잡이 끌기: 타순 · 이름: 교체 · 위치: 맞바꾸기',
                style: text.bodySmall!.copyWith(color: k.inkSub)),
          ),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final h = (box.maxHeight / 9).clamp(36.0, 52.0);
              return ReorderableListView(
                buildDefaultDragHandles: false,
                physics: const ClampingScrollPhysics(),
                onReorderItem: (from, to) {
                  setup.moveOrder(data, teamId, from, to);
                  onChanged();
                },
                children: [
                  for (var i = 0; i < 9; i++)
                    _BatterRow(
                      key: ValueKey(order[i]),
                      index: i,
                      player: data.player(order[i]),
                      position: posOf(order[i]),
                      height: h,
                      striped: i.isEven,
                      onTap: () => replace(i + 1),
                      onPosition: () => swapPosition(i + 1),
                    ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// 라인업 표의 수비 위치. 모르면 빈칸.
String positionShortLabel(String code) => code.isEmpty ? '' : positionLabel(code);

class _BatterRow extends StatelessWidget {
  const _BatterRow({
    super.key,
    required this.index,
    required this.player,
    required this.position,
    required this.height,
    required this.striped,
    required this.onTap,
    required this.onPosition,
  });

  final int index;
  final PlayerCard player;
  final String position;
  final double height;
  final bool striped;
  final VoidCallback onTap;
  final VoidCallback onPosition;

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    final text = Theme.of(context).textTheme;
    final slot = index + 1;
    return Material(
      color: striped ? k.stripe : k.bg,
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            SizedBox(width: 34, child: Center(child: Text('$slot', style: text.titleSmall!.copyWith(color: k.inkSub)))),
            Expanded(
              child: Semantics(
                button: true,
                label: '$slot번 ${player.name}, 타율 ${avg(player.battingAverage)}. 눌러서 다른 타자로 교체',
                excludeSemantics: true,
                child: InkWell(
                  onTap: onTap,
                  child: SizedBox.expand(
                    child: Row(
                      children: [
                        Expanded(child: Text(player.name, style: text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
                        Text('타율 ${avg(player.battingAverage)}',
                            style: text.bodySmall!.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                        const SizedBox(width: 8),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Semantics(
              button: true,
              label: '$slot번 ${player.name} 수비 위치 ${position.isEmpty ? '없음' : position}. 눌러서 다른 타자와 위치 바꾸기',
              excludeSemantics: true,
              child: InkWell(
                onTap: onPosition,
                borderRadius: BorderRadius.circular(cardRadius),
                child: Container(
                  width: 72,
                  height: height - 8,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border.all(color: k.baseOff.withValues(alpha: 0.5)),
                    borderRadius: BorderRadius.circular(cardRadius),
                  ),
                  child: Text(position.isEmpty ? '-' : position, style: text.bodySmall!.copyWith(color: k.ink)),
                ),
              ),
            ),
            ReorderableDragStartListener(
              index: index,
              child: Semantics(
                label: '$slot번 타순 옮기기 손잡이',
                child: SizedBox(width: 44, height: height, child: Icon(Icons.drag_handle, color: k.inkSub)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 수비 위치를 맞바꿀 타자 고르기.
class _PositionSwapSheet extends StatelessWidget {
  const _PositionSwapSheet({required this.title, required this.options});

  final String title;

  /// (선수 ID, "n번 이름", 수비 위치)
  final List<(String, String, String)> options;

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(keepAll(title), style: text.titleLarge),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final (i, (id, name, pos)) in options.indexed)
                    Material(
                      color: i.isEven ? k.stripe : Colors.transparent,
                      child: InkWell(
                        onTap: () => Navigator.pop(context, id),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            child: Row(
                              children: [
                                Expanded(child: Text(name, style: text.titleSmall)),
                                Text(pos.isEmpty ? '-' : pos, style: text.bodyMedium!.copyWith(color: k.inkSub)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ④ 승리 예측: 두 팀 중 하나. 팀마다 시즌 성적과 이번 경기 선발.
class _PredictStep extends StatelessWidget {
  const _PredictStep({required this.setup, required this.data, required this.onChanged});

  final GameSetup setup;
  final AppData data;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    final text = Theme.of(context).textTheme;

    Widget pick(String side, String teamId) {
      final t = data.team(teamId);
      final selected = setup.predictedWinnerId == teamId;
      final sp = data.player(setup.starterOf(data, teamId));
      final fg = selected ? k.onBand : k.ink;
      final sub = selected ? k.onBand : k.inkSub;
      return _PickTile(
        selected: selected,
        radio: true,
        minHeight: 88,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        semanticsLabel: '$side ${t.name} 승리 예측',
        onTap: () {
          setup.predictedWinnerId = teamId;
          onChanged();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(side, style: text.bodySmall!.copyWith(color: sub)),
            Row(
              children: [
                TeamLogo(team: t, size: 30),
                const SizedBox(width: 8),
                Expanded(child: Text(t.name, style: text.headlineSmall!.copyWith(color: fg))),
              ],
            ),
            Text(
              keepAll('승률 ${t.winRate.toStringAsFixed(3)}, 타율 ${avg(t.battingAverage)}, 평균자책 ${era(t.era)}, 선발 ${sp.name}'),
              style: text.bodySmall!.copyWith(color: sub),
            ),
          ],
        ),
      );
    }

    final watch = setup.watchOnly;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      children: [
        Text(keepAll('이길 팀을 고르면 확정 후 경기 결과로 채점합니다 (적중 ${RecordBook.pointsPerHit}점).'),
            style: text.bodySmall!.copyWith(color: k.inkSub)),
        const SizedBox(height: 8),
        pick('원정', setup.awayId!),
        const SizedBox(height: 8),
        pick('홈', setup.homeId!),
        const SizedBox(height: 16),
        _PickTile(
          selected: watch,
          radio: true,
          minHeight: 64,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          semanticsLabel: '예측 없이 돌려보기. 확정하지 않고 경기만 봅니다. 경기 결과는 기록에 남고 예측 점수는 없습니다.',
          onTap: () {
            setup.watchOnly = true;
            onChanged();
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('예측 없이 돌려보기', style: text.titleMedium!.copyWith(color: watch ? k.onBand : k.ink)),
              Text(keepAll('확정 없이 경기만 봅니다. 두 팀 모두 정한 불펜 운용대로 앱이 운영합니다. 경기 결과는 내 기록에 남고, 예측 점수와 적중률에는 들어가지 않습니다.'),
                  style: text.bodySmall!.copyWith(color: watch ? k.onBand : k.inkSub)),
            ],
          ),
        ),
      ],
    );
  }
}

/// ③ 불펜: 원정·홈을 바꿔 보며 역할(필승조·추격조·마무리)마다 나올 투수를 정한다.
/// 교체 시점이 되면 경기 상황에 맞는 역할에서 아직 안 나온 투수가 올라간다.
class _BullpenStep extends StatelessWidget {
  const _BullpenStep({
    required this.setup,
    required this.data,
    required this.home,
    required this.onSide,
    required this.onChanged,
  });

  final GameSetup setup;
  final AppData data;
  final bool home;
  final ValueChanged<bool> onSide;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    final text = Theme.of(context).textTheme;
    final teamId = home ? setup.homeId! : setup.awayId!;
    final plan = setup.bullpenOf(data, teamId);
    final auto = setup.isAutoBullpen(data, teamId);
    final short = data.team(teamId).shortName;

    Future<void> edit(int index) async {
      final current = plan.slots[index];
      final chosen = await pickPlayer(
        context,
        title: '$short ${BullpenPlan.slotLabel(index)} 고르기',
        note: '선발 요원(시즌 선발 5경기 이상)은 나오지 않습니다. 이미 다른 칸에 있는 투수를 고르면 두 칸을 맞바꿉니다.',
        candidateIds: [for (final id in setup.bullpenCandidates(data, teamId)) if (id != current) id],
        data: data,
        pitcher: true,
      );
      if (chosen == null) return;
      setup.setBullpen(teamId, plan.withSlot(index, chosen));
      onChanged();
    }

    Widget side(String label, bool isHome) {
      final t = data.team(isHome ? setup.homeId! : setup.awayId!);
      return Expanded(
        child: _PickTile(
          selected: home == isHome,
          radio: true,
          minHeight: 44,
          onTap: () => onSide(isHome),
          semanticsLabel: '$label ${t.name} 불펜 보기',
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            child: Text('$label ${t.shortName}', style: text.titleSmall!.copyWith(color: home == isHome ? k.onBand : k.ink)),
          ),
        ),
      );
    }

    final rows = <(String, String?, int)>[
      for (var i = 0; i < BullpenPlan.slotCount; i++) (BullpenPlan.slotLabel(i), plan.slots[i], i),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [side('원정', false), const SizedBox(width: 8), side('홈', true)]),
          SectionTitle(
            auto ? '기본 불펜 운용' : '바꾼 불펜 운용',
            padding: const EdgeInsets.fromLTRB(4, 8, 0, 0),
            // 버튼이 없을 때도 자리를 남겨 두어, 수정 순간 제목 줄 높이가 바뀌며 목록이 밀리지 않게 한다.
            trailing: Visibility(
              visible: !auto,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: TextButton(
                onPressed: () {
                  setup.resetBullpen(teamId);
                  onChanged();
                },
                child: const Text('기본으로 되돌리기'),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Text(
              keepAll('선발 ${data.player(setup.starterOf(data, teamId)).name}은 잘 던지면 완투까지, 많이 맞으면 일찍 내려갑니다. '
                  '7회 이후 접전엔 필승조, 9회 이후 1~3점 앞서면 마무리, 이른 이닝·큰 점수 차엔 추격조가 위에서부터 나옵니다. '
                  '예측한 팀은 경기 중에 직접 바꿀 수도 있습니다.'),
              style: text.bodySmall!.copyWith(color: k.inkSub),
            ),
          ),
          Expanded(
            child: ListView(
              physics: const ClampingScrollPhysics(),
              children: [
                for (final (i, r) in rows.indexed)
                  _BullpenRow(
                    label: r.$1,
                    player: r.$2 == null ? null : data.player(r.$2!),
                    striped: i.isEven,
                    onTap: () => edit(r.$3),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BullpenRow extends StatelessWidget {
  const _BullpenRow({required this.label, required this.player, required this.striped, required this.onTap});

  final String label;
  final PlayerCard? player;
  final bool striped;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    final text = Theme.of(context).textTheme;
    final p = player;
    return Semantics(
      button: true,
      label: '$label 투수 ${p?.name ?? '없음'}${p == null ? '' : ', ${pitcherLine(p)}'}. 눌러서 바꾸기',
      excludeSemantics: true,
      child: Material(
        color: striped ? k.stripe : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 6, 12, 6),
              child: Row(
                children: [
                  SizedBox(width: 68, child: Center(child: Text(label, style: text.labelMedium!.copyWith(color: k.inkSub)))),
                  if (p != null) ...[
                    PlayerPhoto(key: ValueKey(p.id), player: p, size: 34),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p?.name ?? '정하지 않음', style: p == null ? text.bodyMedium!.copyWith(color: k.inkSub) : text.titleSmall),
                        if (p != null)
                          // 기록이 길면(선발·세이브·홀드가 모두 있으면) 어절 단위로 두 줄까지.
                          Text(keepAll(pitcherLine(p)), style: text.bodySmall!.copyWith(color: k.inkSub), maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
