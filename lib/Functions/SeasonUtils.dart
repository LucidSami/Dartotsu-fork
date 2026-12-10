const List<String> anilistSeasons = ["WINTER", "SPRING", "SUMMER", "FALL"];
const List<String> malSeasons = ["winter", "spring", "summer", "fall"];

/// Maps a 1-based calendar month (1..12) to the 0-based anime season index:
/// 0 = Winter (Jan-Mar), 1 = Spring (Apr-Jun), 2 = Summer (Jul-Sep), 3 = Fall (Oct-Dec).
int seasonIndexForMonth(int month) {
  final clamped = month.clamp(1, 12);
  return (clamped - 1) ~/ 3;
}

/// Resolves a season/year pair offset from [now] (e.g. -1 = previous, 0 = current, +1 = next).
Map<String, int> resolveSeasonOffset(
  DateTime now,
  int offset, {
  List<String> seasons = anilistSeasons,
}) {
  final currentIdx = seasonIndexForMonth(now.month);
  final total = now.year * 4 + currentIdx + offset;
  final targetYear = total >= 0 ? total ~/ 4 : -((-total + 3) ~/ 4);
  final targetIdx = ((total % 4) + 4) % 4;
  return {seasons[targetIdx]: targetYear};
}

/// Returns [previousSeason, thisSeason, nextSeason] relative to [now].
List<Map<String, int>> resolveCurrentSeasons(
  DateTime now, {
  List<String> seasons = anilistSeasons,
}) {
  return [
    resolveSeasonOffset(now, -1, seasons: seasons),
    resolveSeasonOffset(now, 0, seasons: seasons),
    resolveSeasonOffset(now, 1, seasons: seasons),
  ];
}
