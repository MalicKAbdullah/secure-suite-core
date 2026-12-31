import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:core_update/src/whats_new.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// A newer release available for the app.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.downloadUrl,
    required this.releaseUrl,
    this.publishedAt,
  });

  /// Clean version, e.g. `1.4.0` (no leading `v`).
  final String version;

  /// Release notes (GitHub release body); may be empty.
  final String notes;

  /// The changes a user would notice, from [notes].
  Map<NewsKind?, List<NewsItem>> get whatsNew => WhatsNew.ofRelease(notes);

  /// The APK built for this phone's processor.
  final String downloadUrl;

  /// The release's web page.
  final String releaseUrl;

  /// When the release came out.
  final DateTime? publishedAt;
}

/// What an update check found. A check that could not reach a verdict says
/// why: it never reports "up to date" without having seen the latest release.
sealed class UpdateCheck {
  const UpdateCheck();
}

/// The latest release is not newer than the running build.
final class UpToDate extends UpdateCheck {
  const UpToDate();
}

/// A newer release with an APK for this phone.
final class UpdateAvailable extends UpdateCheck {
  const UpdateAvailable(this.info);

  final UpdateInfo info;
}

/// The check could not tell; [reason] is a plain sentence for the user.
final class UpdateCheckFailed extends UpdateCheck {
  const UpdateCheckFailed(this.reason);

  final String reason;
}

/// Checks a GitHub repo's latest release and opens its APK to update.
abstract interface class IUpdateService {
  /// Compares the latest release with the running build.
  Future<UpdateCheck> check();

  /// Downloads the release APK and hands it to Android's package installer
  /// (the system shows the install prompt). Returns whether the installer was
  /// launched. Requires the app to hold REQUEST_INSTALL_PACKAGES.
  Future<bool> openDownload(UpdateInfo info);
}

/// What the last answer from GitHub said, kept between checks: the release
/// with its ETag, so an unchanged release is confirmed by a conditional
/// request that does not count against GitHub's limit, and the time the
/// limit resets when it was reached, so no request is made before then.
class ReleaseCache {
  const ReleaseCache({this.etag, this.release, this.limitedUntil});

  factory ReleaseCache.fromJson(Map<String, Object?> j) => ReleaseCache(
        etag: j['etag'] as String?,
        release: j['release'] as String?,
        limitedUntil: switch (j['limitedUntil']) {
          final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
          _ => null,
        },
      );

  final String? etag;

  /// The release's JSON as GitHub sent it.
  final String? release;
  final DateTime? limitedUntil;

  Map<String, Object?> toJson() => {
        'etag': etag,
        'release': release,
        'limitedUntil': limitedUntil?.millisecondsSinceEpoch,
      };
}

/// Where [ReleaseCache] is kept.
abstract interface class ReleaseCacheStore {
  Future<ReleaseCache> read();
  Future<void> write(ReleaseCache cache);
}

/// A [ReleaseCacheStore] in a file in the app's private support directory.
final class FileReleaseCacheStore implements ReleaseCacheStore {
  const FileReleaseCacheStore();

  Future<File> _file() async => File(
      '${(await getApplicationSupportDirectory()).path}/update_check.json');

  @override
  Future<ReleaseCache> read() async {
    final file = await _file();
    if (!await file.exists()) return const ReleaseCache();
    // [write] replaces the file in one rename, so it always holds a whole
    // cache.
    return ReleaseCache.fromJson(
      jsonDecode(await file.readAsString()) as Map<String, Object?>,
    );
  }

  @override
  Future<void> write(ReleaseCache cache) async {
    final file = await _file();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(cache.toJson()), flush: true);
    await tmp.rename(file.path);
  }
}

/// GitHub-releases implementation. Unauthenticated (public repos), so it
/// shares GitHub's limit of 60 requests an hour per network with every
/// other app there; conditional requests keep an unchanged release free.
final class GithubUpdateService implements IUpdateService {
  GithubUpdateService({
    required this.owner,
    required this.repo,
    http.Client? client,
    Future<String> Function()? currentVersion,
    ReleaseCacheStore? cache,
    DateTime Function()? now,
    Abi? abi,
  })  : _client = client ?? http.Client(),
        _currentVersion = currentVersion ?? _platformVersion,
        _cache = cache ?? const FileReleaseCacheStore(),
        _now = now ?? DateTime.now,
        _abi = abi ?? Abi.current();

  final String owner;
  final String repo;
  final http.Client _client;
  final Future<String> Function() _currentVersion;
  final ReleaseCacheStore _cache;
  final DateTime Function() _now;
  final Abi _abi;

  /// How long a check waits for GitHub's answer. A stalled connection
  /// otherwise holds the check open until the OS gives up, minutes later.
  static const answerTimeout = Duration(seconds: 15);

  static Future<String> _platformVersion() async =>
      (await PackageInfo.fromPlatform()).version;

  @override
  Future<UpdateCheck> check() async {
    // The cache lives on the phone's storage, which can refuse a read or a
    // write (full, unmounted); that is a failed check with its reason, like
    // a network error.
    try {
      return await _check();
    } on FileSystemException catch (e) {
      return UpdateCheckFailed(
        "Couldn't use this phone's storage for the update check "
        '(${e.message}).',
      );
    }
  }

  Future<UpdateCheck> _check() async {
    final cache = await _cache.read();
    final limitedUntil = cache.limitedUntil;
    if (limitedUntil != null && _now().isBefore(limitedUntil)) {
      return _limited(limitedUntil);
    }

    final http.Response resp;
    try {
      resp = await _client.get(
        Uri.parse('https://api.github.com/repos/$owner/$repo/releases/latest'),
        headers: {
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
          if (cache.etag != null && cache.release != null)
            'If-None-Match': cache.etag!,
        },
      ).timeout(answerTimeout);
    } on TimeoutException {
      return const UpdateCheckFailed(
        "GitHub didn't answer in time. Check your connection and try again.",
      );
    } on SocketException {
      return const UpdateCheckFailed('No internet connection.');
    } on http.ClientException catch (e) {
      return UpdateCheckFailed("Couldn't reach GitHub (${e.message}).");
    }

    final reset = _resetOf(resp);
    if ((resp.statusCode == 403 || resp.statusCode == 429) && reset != null) {
      await _cache.write(
        ReleaseCache(
          etag: cache.etag,
          release: cache.release,
          limitedUntil: reset,
        ),
      );
      return _limited(reset);
    }
    final String release;
    if (resp.statusCode == 200) {
      release = resp.body;
      await _cache.write(
        ReleaseCache(etag: resp.headers['etag'], release: release),
      );
    } else if (resp.statusCode == 304 && cache.release != null) {
      release = cache.release!;
    } else if (resp.statusCode == 404) {
      return const UpdateCheckFailed('No release has been published yet.');
    } else {
      return UpdateCheckFailed(
        'GitHub answered with an error (HTTP ${resp.statusCode}).',
      );
    }
    return _compare(release);
  }

  /// When GitHub's limit resets, if this answer says it was reached.
  static DateTime? _resetOf(http.Response resp) {
    if (resp.headers['x-ratelimit-remaining'] != '0') return null;
    final reset = int.tryParse(resp.headers['x-ratelimit-reset'] ?? '');
    return reset == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(reset * 1000);
  }

  UpdateCheckFailed _limited(DateTime until) {
    final minutes = until.difference(_now()).inSeconds ~/ 60 + 1;
    return UpdateCheckFailed(
      'GitHub limits how often apps on one network can check for updates. '
      'Try again in $minutes ${minutes == 1 ? 'minute' : 'minutes'}.',
    );
  }

  Future<UpdateCheck> _compare(String body) async {
    final Object? json;
    try {
      json = jsonDecode(body);
    } on FormatException {
      return const UpdateCheckFailed("GitHub's answer could not be read.");
    }
    if (json is! Map<String, dynamic> || json['tag_name'] is! String) {
      return const UpdateCheckFailed("GitHub's answer could not be read.");
    }
    final tag = json['tag_name'] as String;
    final latest = parseVersion(tag);
    final currentRaw = await _currentVersion();
    final current = parseVersion(currentRaw);
    if (latest == null) {
      return UpdateCheckFailed(
        'The latest release, $tag, has no version number.',
      );
    }
    if (current == null) {
      return UpdateCheckFailed(
        "This build's version, $currentRaw, can't be compared.",
      );
    }
    if (!isNewer(latest, current)) return const UpToDate();

    final version = tag.replaceFirst(RegExp('^v'), '');
    final assets = json['assets'];
    final apk = pickApkUrl(assets is List ? assets : const [], _abi);
    if (apk == null) {
      return UpdateCheckFailed(
        'Version $version is out, but no download for this phone is '
        'attached yet. Try again in a few minutes.',
      );
    }
    final body0 = json['body'];
    final page = json['html_url'];
    final published = json['published_at'];
    return UpdateAvailable(
      UpdateInfo(
        version: version,
        notes: body0 is String ? body0.trim() : '',
        downloadUrl: apk,
        releaseUrl: page is String ? page : '',
        publishedAt: published is String
            ? DateTime.tryParse(published)?.toLocal()
            : null,
      ),
    );
  }

  @override
  Future<bool> openDownload(UpdateInfo info) async {
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/update-${info.version}.apk');
    try {
      final resp = await _client
          .send(http.Request('GET', Uri.parse(info.downloadUrl)))
          .timeout(answerTimeout);
      if (resp.statusCode != 200) return _openInBrowser(info);
      // Streamed to the file, so the APK is never held in memory whole.
      final sink = file.openWrite();
      try {
        await resp.stream.pipe(sink);
      } finally {
        await sink.close();
      }
    } on Exception {
      if (await file.exists()) await file.delete();
      return _openInBrowser(info);
    }
    final result = await OpenFilex.open(
      file.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) return _openInBrowser(info);
    return true;
  }

  /// When the APK cannot be fetched or opened here, the browser downloads it
  /// and Android installs it from there.
  Future<bool> _openInBrowser(UpdateInfo info) => launchUrl(
        Uri.parse(info.downloadUrl),
        mode: LaunchMode.externalApplication,
      );

  /// Parses `v1.4.0` / `1.4.0+3` into `[1, 4, 0]`; null when unparseable.
  static List<int>? parseVersion(String raw) {
    final core = raw.replaceFirst(RegExp('^v'), '').split('+').first.trim();
    if (core.isEmpty) return null;
    final parts = core.split('.');
    final nums = <int>[];
    for (final p in parts) {
      final n = int.tryParse(p);
      if (n == null) return null;
      nums.add(n);
    }
    return nums.isEmpty ? null : nums;
  }

  /// True when [latest] is a higher version than [current], component-wise.
  static bool isNewer(List<int> latest, List<int> current) {
    final len = latest.length > current.length ? latest.length : current.length;
    for (var i = 0; i < len; i++) {
      final a = i < latest.length ? latest[i] : 0;
      final b = i < current.length ? current[i] : 0;
      if (a != b) return a > b;
    }
    return false;
  }

  /// The Android ABI name in a release's APK names, for [abi].
  static String? abiName(Abi abi) => switch (abi) {
        Abi.androidArm64 => 'arm64-v8a',
        Abi.androidArm => 'armeabi-v7a',
        Abi.androidX64 => 'x86_64',
        Abi.androidIA32 => 'x86',
        _ => null,
      };

  /// The end of the APK name an update downloads on [abi], where a release
  /// has one: a byte-identical copy of the processor's APK, so GitHub's
  /// per-file download counts tell updates from new installs. The name leaves
  /// out [abiName], which keeps it from anything that picks a download by
  /// that.
  static String? updateApkSuffix(Abi abi) => switch (abi) {
        Abi.androidArm64 => '-update-arm64.apk',
        Abi.androidArm => '-update-arm32.apk',
        _ => null,
      };

  /// The APK to update this phone's processor ([abi]) with: its update copy,
  /// else its APK, else the universal one that runs everywhere. A release's
  /// `-store` APK is the build without this updater, never the one to update
  /// to.
  static String? pickApkUrl(List<dynamic> assets, Abi abi) {
    final update = updateApkSuffix(abi);
    final name0 = abiName(abi);
    // A whole part of the name, so x86 never matches an x86_64 APK.
    final mine = name0 == null
        ? null
        : RegExp('(^|[-.])${RegExp.escape(name0)}([-.]|\$)');
    String? own;
    String? universal;
    for (final a in assets) {
      if (a is! Map<String, dynamic>) continue;
      final name = (a['name'] as String?)?.toLowerCase() ?? '';
      final url = a['browser_download_url'] as String?;
      if (url == null || !name.endsWith('.apk') || name.contains('-store')) {
        continue;
      }
      if (update != null && name.endsWith(update)) return url;
      if (mine != null && mine.hasMatch(name)) own ??= url;
      if (name.contains('universal')) universal ??= url;
    }
    return own ?? universal;
  }
}

/// What a manual "Check now" tells the user, the same in every app.
String updateCheckMessage(UpdateCheck check) => switch (check) {
      UpToDate() => "You're on the latest version.",
      UpdateAvailable(:final info) => 'Version ${info.version} is available.',
      UpdateCheckFailed(:final reason) => "Couldn't check for updates. $reason",
    };
