/// How long an app is installed before it asks for a star.
const Duration starMinimumAge = Duration(days: 14);

/// How long "Not now" keeps the card away.
const Duration starPostponement = Duration(days: 7);

/// Which of the card's two showings is on screen. The first can be put off;
/// the second is the last.
enum StarShowing { first, second }

/// How far an app has got with asking.
sealed class StarAsk {
  const StarAsk();

  /// Reads what [StarAnswer.encode] wrote; null is nothing written yet.
  factory StarAsk.decode(String? stored) {
    if (stored == null) return const StarNotAsked();
    if (stored == StarFinished._tag) return const StarFinished();
    if (stored.startsWith(StarPostponed._prefix)) {
      return StarPostponed(
        DateTime.fromMillisecondsSinceEpoch(
          int.parse(stored.substring(StarPostponed._prefix.length)),
        ),
      );
    }
    throw FormatException('Unknown star card state', stored);
  }
}

/// The card has not been answered.
final class StarNotAsked extends StarAsk {
  const StarNotAsked();
}

/// A state an answer put the card in, which is what gets stored.
sealed class StarAnswer extends StarAsk {
  const StarAnswer();

  String encode();
}

/// "Not now" on the first showing, at [at].
final class StarPostponed extends StarAnswer {
  const StarPostponed(this.at);

  static const String _prefix = 'postponed:';

  final DateTime at;

  @override
  String encode() => '$_prefix${at.millisecondsSinceEpoch}';
}

/// Starred, or declined for good. The card never shows again.
final class StarFinished extends StarAnswer {
  const StarFinished();

  static const String _tag = 'finished';

  @override
  String encode() => _tag;
}

/// The showing that is due, if any.
///
/// [installedAt] and [ask] are null while unknown, and the card waits for
/// both. [ready] is the app's word that it is doing its job for this user and
/// nothing else on the screen needs attention.
StarShowing? starShowing({
  required DateTime now,
  required DateTime? installedAt,
  required StarAsk? ask,
  required bool ready,
}) {
  if (!ready ||
      installedAt == null ||
      now.difference(installedAt) < starMinimumAge) {
    return null;
  }
  return switch (ask) {
    StarNotAsked() => StarShowing.first,
    StarPostponed(:final at) =>
      now.difference(at) >= starPostponement ? StarShowing.second : null,
    StarFinished() || null => null,
  };
}
