import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kbo_app/data/app_data.dart';
import 'package:kbo_app/widgets/standings_table.dart';

void main() {
  test('승률이 같으면 공동 순위, 다음 순위는 건너뛴다', () {
    final data = AppData.parse(File('assets/data/season_dataset.json').readAsStringSync());
    final rows = StandingsTable.ranked(data.teams);
    expect(StandingsTable.ranks(rows), [for (var i = 1; i <= rows.length; i++) i]);

    // 같은 팀을 두 번 넣으면 승률이 같다.
    final tied = StandingsTable.ranked([rows[0], rows[1], rows[1], rows[2]]);
    expect(StandingsTable.ranks(tied), [1, 2, 2, 4]);
  });
}
