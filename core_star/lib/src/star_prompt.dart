import 'package:core_star/src/star_project.dart';
import 'package:core_star/src/star_rule.dart';
import 'package:core_star/src/star_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// One app's request for a star: what it knows and what the answers do. An
/// app makes one and hands it to its card and Settings row.
///
/// Everything but [project] is a platform seam that tests replace.
final class StarPrompt extends ChangeNotifier {
  StarPrompt(
    this.project, {
    StarStore store = const NoBackupStarStore(),
    Future<DateTime?> Function()? installTime,
    DateTime Function()? now,
    Future<bool> Function(Uri)? launch,
  })  : _store = store,
        _installTime = installTime ?? _platformInstallTime,
        _now = now ?? DateTime.now,
        _launch = launch ?? _launchExternally;

  final StarProject project;
  final StarStore _store;
  final Future<DateTime?> Function() _installTime;
  final DateTime Function() _now;
  final Future<bool> Function(Uri) _launch;

  Future<void>? _loading;
  DateTime? _installedAt;
  StarAsk? _ask;

  /// When the app was first installed; updates keep it.
  static Future<DateTime?> _platformInstallTime() async =>
      (await PackageInfo.fromPlatform()).installTime;

  /// Opens [link] in the app registered for it, else in the browser.
  static Future<bool> _launchExternally(Uri link) async {
    try {
      return await launchUrl(link, mode: LaunchMode.externalApplication);
    } on PlatformException catch (e) {
      // How url_launcher reports that no activity takes the link.
      if (e.code != 'ACTIVITY_NOT_FOUND') rethrow;
      return false;
    }
  }

  /// Reads the stored answer and the install time, once.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final (stored, installedAt) = await (_store.read(), _installTime()).wait;
    _ask = StarAsk.decode(stored);
    _installedAt = installedAt;
    notifyListeners();
  }

  /// The showing that is due now; none before [load] has finished.
  StarShowing? showing({required bool ready}) => starShowing(
        now: _now(),
        installedAt: _installedAt,
        ask: _ask,
        ready: ready,
      );

  /// "Not now".
  Future<void> postpone() => _answer(StarPostponed(_now()));

  /// "No thanks".
  Future<void> decline() => _answer(const StarFinished());

  /// Opens the project page from the card, and finishes the card once it is
  /// open. False when nothing on the phone can open it.
  Future<bool> star() async {
    final opened = await openPage();
    if (opened) await _answer(const StarFinished());
    return opened;
  }

  /// Opens the project page. False when nothing on the phone can open it.
  Future<bool> openPage() => _launch(project.page);

  Future<void> _answer(StarAnswer answer) async {
    await _store.write(answer.encode());
    _ask = answer;
    notifyListeners();
  }
}
