import 'package:flutter/foundation.dart';

typedef Point = (int x, int y);

String compareStroke(String samples, List<Point> moves, int downs, int ups) {
  final all = <Point>[];
  final current = <Point>[];
  for (final row in samples.trim().split('\n')) {
    if (row.isEmpty) continue;
    final cells = row.split(',');
    final point = (int.parse(cells[3]), int.parse(cells[4]));
    all.add(point);
    if (cells[2] == '0') current.add(point);
  }
  final counts =
      'Windows ${all.length} samples in ${current.length} moves'
      '  /  Dart ${moves.length} moves';
  if (downs != 1 || ups != 1 || current.isEmpty) {
    return 'Incomplete stroke · $counts';
  }
  if (all.length == current.length) return 'No coalescing observed · $counts';
  if (listEquals(all, moves)) return 'All positions in order · $counts';
  if (listEquals(current, moves)) {
    return 'Only current points · ${all.length - current.length} missing · $counts';
  }
  return 'Other mismatch · $counts';
}
