import 'package:core_star/core_star.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final installed = DateTime(2026, 6, 1, 12);
  final ripe = installed.add(const Duration(days: 14));

  StarShowing? showing({
    DateTime? now,
    bool installTimeKnown = true,
    bool ready = true,
    StarAsk? ask = const StarNotAsked(),
  }) =>
      starShowing(
        now: now ?? ripe,
        installedAt: installTimeKnown ? installed : null,
        ask: ask,
        ready: ready,
      );

  test('due 14 days after install, not an hour sooner', () {
    expect(
      showing(now: installed.add(const Duration(days: 13, hours: 23))),
      isNull,
    );
    expect(showing(now: ripe), StarShowing.first);
  });

  test('waits for readiness, the install time and the stored answer', () {
    expect(showing(ready: false), isNull);
    expect(showing(installTimeKnown: false), isNull);
    expect(showing(ask: null), isNull);
  });

  group('after "Not now"', () {
    final ask = StarPostponed(ripe);

    test('the second showing comes 7 days later, not an hour sooner', () {
      expect(
        showing(ask: ask, now: ripe.add(const Duration(days: 6, hours: 23))),
        isNull,
      );
      expect(
        showing(ask: ask, now: ripe.add(const Duration(days: 7))),
        StarShowing.second,
      );
    });

    test('the app must still be ready', () {
      expect(
        showing(
            ask: ask, now: ripe.add(const Duration(days: 30)), ready: false),
        isNull,
      );
    });

    test('a clock moved backwards waits', () {
      expect(showing(ask: ask, now: DateTime(2000)), isNull);
      expect(
        showing(ask: ask, now: ripe.subtract(const Duration(days: 1))),
        isNull,
      );
    });
  });

  test('a finished card never returns, whatever the clock says', () {
    for (final now in [DateTime(2000), ripe, DateTime(2100)]) {
      expect(showing(ask: const StarFinished(), now: now), isNull);
    }
  });

  test('stored answers read back', () {
    expect(StarAsk.decode(null), isA<StarNotAsked>());
    expect(StarAsk.decode(const StarFinished().encode()), isA<StarFinished>());
    final back = StarAsk.decode(StarPostponed(ripe).encode());
    expect((back as StarPostponed).at, ripe);
    expect(() => StarAsk.decode('maybe'), throwsFormatException);
  });

  test('the page is derived from the repository', () {
    const project =
        StarProject(appName: 'OpenLock', owner: 'o', repo: 'openlock');
    expect(project.page.toString(), 'https://github.com/o/openlock');
  });
}
