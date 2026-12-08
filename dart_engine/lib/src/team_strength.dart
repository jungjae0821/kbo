import 'dataset.dart';
import 'probability.dart';
import 'team_strength_data.dart';

/// One team's calibrated strength (engine 2.2.0).
///
/// [offense] multiplies the on-base events (walk, hit by pitch, hits) of its
/// batters; [defense] divides the on-base events of the batters it faces, so
/// values above 1 mean a stronger offense or a stronger pitching staff and
/// defense. Strikeouts and other outs keep their weight and the result is
/// normalized again.
class TeamStrength {
  const TeamStrength(this.offense, this.defense);

  static const neutral = TeamStrength(1, 1);

  final double offense;
  final double defense;

  Map<String, double> toJson() => {'offense': offense, 'defense': defense};
}

/// Team strengths fitted for one dataset version. Season records include
/// relievers, bench players, defense, park and schedule, which the matchup of
/// nine starters and the pitcher on the mound does not see; the table closes
/// that gap so simulated team records follow the real season.
class TeamStrengthTable {
  const TeamStrengthTable(this.dataVersion, this.teams);

  /// No adjustment: every team is 1.0 / 1.0 (engine 2.1.0 behavior).
  static const neutral = TeamStrengthTable(null, {});

  /// Dataset version the strengths were fitted for; null for [neutral].
  final String? dataVersion;
  final Map<String, TeamStrength> teams;

  TeamStrength of(String teamId) => teams[teamId] ?? TeamStrength.neutral;

  /// The fitted table when it was made for [dataset], otherwise [neutral]:
  /// strengths from another season or data revision must not be reused.
  static TeamStrengthTable forDataset(SeasonDataset dataset) =>
      calibratedTeamStrength.dataVersion == dataset.dataVersion
          ? calibratedTeamStrength
          : neutral;

  /// Applies the batting team's offense and the fielding team's defense.
  EventProbabilities adjust(
    EventProbabilities probabilities,
    String offenseTeamId,
    String defenseTeamId,
  ) {
    final multiplier = of(offenseTeamId).offense / of(defenseTeamId).defense;
    return multiplier == 1 ? probabilities : probabilities.scaleOnBase(multiplier);
  }

  Map<String, dynamic> toJson() => {
        'data_version': dataVersion,
        'teams': {for (final e in teams.entries) e.key: e.value.toJson()},
      };
}
