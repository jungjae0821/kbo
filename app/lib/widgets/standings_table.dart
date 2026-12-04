import 'package:flutter/material.dart';

import '../data/app_data.dart';
import '../state/labels.dart';
import '../theme/kbo_theme.dart';
import 'team_images.dart';

/// 정규시즌 순위표: 열 10개를 한 화면 폭에 넣는다 (초안 판정 17·18).
/// 승률 순, 게임차는 1위 기준 ((1위 승 - 승) + (패 - 1위 패)) / 2.
/// KBO 순위처럼 승률이 같으면 같은 순위로 적고 다음 순위는 그만큼 건너뛴다 (예: 1, 2, 2, 4).
class StandingsTable extends StatelessWidget {
  const StandingsTable({super.key, required this.teams, this.rowHeight = 36});

  final List<TeamSummary> teams;
  final double rowHeight;

  /// 열 이름과 폭 비율. 합 100.
  static const _columns = [
    ('순위', 7.0),
    ('팀', 21.0),
    ('승률', 12.0),
    ('게임차', 10.0),
    ('경기', 8.0),
    ('승', 7.5),
    ('패', 7.5),
    ('무', 5.5),
    ('타율', 11.0),
    ('평균\n자책', 10.5),
  ];

  static List<TeamSummary> ranked(List<TeamSummary> teams) =>
      [...teams]..sort((a, b) => b.winRate.compareTo(a.winRate));

  /// [ranked] 순서의 각 팀 순위. 승률이 같으면 공동 순위.
  static List<int> ranks(List<TeamSummary> rows) {
    final result = <int>[];
    for (var i = 0; i < rows.length; i++) {
      final tied = i > 0 && (rows[i].winRate - rows[i - 1].winRate).abs() < 1e-9;
      result.add(tied ? result[i - 1] : i + 1);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    final text = Theme.of(context).textTheme;
    final head = text.labelSmall!.copyWith(color: k.inkSub, height: 1.15);
    final num = text.bodySmall!.copyWith(fontSize: 13, height: 1.2, fontFeatures: const [FontFeature.tabularFigures()]);
    final rows = ranked(teams);
    final top = rows.first;
    final rank = ranks(rows);

    String gb(TeamSummary t) {
      final v = ((top.wins - t.wins) + (t.losses - top.losses)) / 2;
      return v.toStringAsFixed(1);
    }

    Widget cell(String s, TextStyle style, {Alignment align = Alignment.center}) => Align(
          alignment: align,
          child: Text(s, style: style, maxLines: s.contains('\n') ? 2 : 1, overflow: TextOverflow.clip, textAlign: TextAlign.center),
        );

    final widths = {for (final (i, c) in _columns.indexed) i: FractionColumnWidth(c.$2 / 100)};

    return Semantics(
      label: '정규시즌 순위표, ${rows.length}개 팀',
      child: Table(
        columnWidths: widths,
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            children: [
              for (final (i, c) in _columns.indexed)
                SizedBox(
                  height: 32,
                  child: cell(c.$1, head,
                      align: i == 1 ? Alignment.centerLeft : Alignment.center),
                ),
            ],
          ),
          for (final (i, t) in rows.indexed)
            TableRow(
              decoration: i.isEven ? BoxDecoration(color: k.stripe) : null,
              children: [
                SizedBox(height: rowHeight, child: cell('${rank[i]}', text.labelMedium!.copyWith(color: k.inkSub, fontSize: 13))),
                Semantics(
                  label: '${rank[i]}위 ${t.name}, 승률 ${t.winRate.toStringAsFixed(3)}, ${t.wins}승 ${t.losses}패 ${t.ties}무',
                  excludeSemantics: true,
                  // 엠블럼 + 짧은 팀 이름. 좁으면 이름이 줄어든다.
                  child: Row(
                    children: [
                      TeamLogo(team: t, size: (rowHeight - 10).clamp(18.0, 26.0)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(t.shortName, style: text.titleSmall!.copyWith(fontSize: 14), maxLines: 1),
                        ),
                      ),
                    ],
                  ),
                ),
                cell(t.winRate.toStringAsFixed(3), text.titleSmall!.copyWith(fontSize: 13.5, color: k.accent)),
                cell(gb(t), num),
                cell('${t.games}', num),
                cell('${t.wins}', num),
                cell('${t.losses}', num),
                cell('${t.ties}', num),
                cell(t.battingAverage == null ? '-' : t.battingAverage!.toStringAsFixed(3), num),
                cell(era(t.era), num),
              ],
            ),
        ],
      ),
    );
  }
}
