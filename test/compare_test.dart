import 'package:flutter_test/flutter_test.dart';
import 'package:pen_probe/compare.dart';

void main() {
  const points = [(0, 0), (5, 9), (10, 0)];
  const batch = '1,3,2,0,0,256,101\n1,3,1,5,9,512,102\n1,3,0,10,0,768,103\n';
  test(
    'preserved bend',
    () =>
        expect(compareStroke(batch, points, 1, 1), startsWith('All positions')),
  );
  test(
    'only the endpoint',
    () => expect(
      compareStroke(batch, [points.last], 1, 1),
      contains('2 missing'),
    ),
  );
  test(
    'no coalescing is inconclusive',
    () => expect(
      compareStroke('1,1,0,10,0,768,103\n', [points.last], 1, 1),
      startsWith('No coalescing'),
    ),
  );
  test(
    'missing up is inconclusive',
    () => expect(compareStroke(batch, points, 1, 0), startsWith('Incomplete')),
  );
  test(
    'incorrect order is a different mismatch',
    () => expect(
      compareStroke(batch, points.reversed.toList(), 1, 1),
      startsWith('Other mismatch'),
    ),
  );
  test(
    'duplicate current point is detected',
    () => expect(
      compareStroke(batch, [...points, points.last], 1, 1),
      startsWith('Other mismatch'),
    ),
  );
  test(
    'mixed batches preserve all endpoints',
    () => expect(
      compareStroke('${batch}2,1,0,15,0,256,104\n', [(10, 0), (15, 0)], 1, 1),
      contains('2 missing'),
    ),
  );
}
