import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:core_update/core_update.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

class _FakeClient extends http.BaseClient {
  _FakeClient(this._handler);
  final Future<http.Response> Function(http.BaseRequest) _handler;
  final requests = <http.BaseRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    final r = await _handler(request);
    return http.StreamedResponse(
      Stream.value(utf8.encode(r.body)),
      r.statusCode,
      headers: r.headers,
    );
  }
}

class _MemoryCache implements ReleaseCacheStore {
  ReleaseCache value = const ReleaseCache();

  @override
  Future<ReleaseCache> read() async => value;

  @override
  Future<void> write(ReleaseCache cache) async => value = cache;
}

class _BrokenStorage implements ReleaseCacheStore {
  _BrokenStorage({this.failRead = false});
  final bool failRead;

  @override
  Future<ReleaseCache> read() async => failRead
      ? throw const FileSystemException('Permission denied')
      : const ReleaseCache();

  @override
  Future<void> write(ReleaseCache cache) async =>
      throw const FileSystemException('No space left on device');
}

String _release({required String tag, List<String> assets = const []}) =>
    jsonEncode({
      'tag_name': tag,
      'body': "What's new:\n- Faster startup",
      'html_url': 'https://github.com/o/r/releases/$tag',
      'published_at': '2027-01-02T09:00:00Z',
      'assets': [
        for (final a in assets)
          {'name': a, 'browser_download_url': 'https://dl/$a'},
      ],
    });

const _apks = [
  'app-v1.4.0-x86_64.apk',
  'app-v1.4.0-armeabi-v7a.apk',
  'app-v1.4.0-arm64-v8a.apk',
  'app-v1.4.0-store.apk',
];

void main() {
  final now = DateTime(2026, 12, 8, 12);

  GithubUpdateService svc(
    _FakeClient c, {
    String current = '1.3.0',
    _MemoryCache? cache,
    Abi abi = Abi.androidArm64,
  }) =>
      GithubUpdateService(
        owner: 'o',
        repo: 'r',
        client: c,
        currentVersion: () async => current,
        cache: cache ?? _MemoryCache(),
        now: () => now,
        abi: abi,
      );

  _FakeClient answering(
    String body, {
    int status = 200,
    Map<String, String> headers = const {},
  }) =>
      _FakeClient((_) async => http.Response(body, status, headers: headers));

  group('version parsing and comparing', () {
    test('parses v-prefixed and build-suffixed versions', () {
      expect(GithubUpdateService.parseVersion('v1.4.0'), [1, 4, 0]);
      expect(GithubUpdateService.parseVersion('1.4.0+3'), [1, 4, 0]);
      expect(GithubUpdateService.parseVersion('nope'), isNull);
      expect(GithubUpdateService.parseVersion(''), isNull);
    });

    test('isNewer compares component-wise', () {
      expect(GithubUpdateService.isNewer([1, 4, 0], [1, 3, 9]), isTrue);
      expect(GithubUpdateService.isNewer([1, 4, 0], [1, 4, 0]), isFalse);
      expect(GithubUpdateService.isNewer([1, 3, 0], [1, 4, 0]), isFalse);
      expect(GithubUpdateService.isNewer([2, 0], [1, 9, 9]), isTrue);
      expect(GithubUpdateService.isNewer([1, 10, 0], [1, 9, 0]), isTrue);
    });
  });

  group('the APK for this phone', () {
    List<Map<String, dynamic>> assets(List<String> names) => [
          for (final n in names) {'name': n, 'browser_download_url': n},
        ];

    test("each processor gets its own build", () {
      expect(
        GithubUpdateService.pickApkUrl(assets(_apks), Abi.androidArm64),
        'app-v1.4.0-arm64-v8a.apk',
      );
      expect(
        GithubUpdateService.pickApkUrl(assets(_apks), Abi.androidArm),
        'app-v1.4.0-armeabi-v7a.apk',
      );
      expect(
        GithubUpdateService.pickApkUrl(assets(_apks), Abi.androidX64),
        'app-v1.4.0-x86_64.apk',
      );
    });

    test('x86 never takes the x86_64 build', () {
      expect(
        GithubUpdateService.pickApkUrl(assets(_apks), Abi.androidIA32),
        isNull,
      );
    });

    test('the universal build when there is none for this processor', () {
      expect(
        GithubUpdateService.pickApkUrl(
          assets(['a-x86_64.apk', 'a-universal.apk']),
          Abi.androidArm64,
        ),
        'a-universal.apk',
      );
    });

    test('never the store build, nor a file that is not an APK', () {
      expect(
        GithubUpdateService.pickApkUrl(
          assets(['a-store.apk', 'notes.txt']),
          Abi.androidArm64,
        ),
        isNull,
      );
    });
  });

  group('update copies', () {
    const copies = [
      'app-v1.4.0-update-arm64.apk',
      'app-v1.4.0-update-arm32.apk',
    ];
    const release = [..._apks, 'app-v1.4.0-universal.apk', ...copies];

    String? pick(List<String> names, Abi abi) => GithubUpdateService.pickApkUrl(
          [
            for (final n in names) {'name': n, 'browser_download_url': n},
          ],
          abi,
        );

    test('each arm processor takes its own copy, in any asset order', () {
      for (final order in [release, release.reversed.toList()]) {
        expect(pick(order, Abi.androidArm64), 'app-v1.4.0-update-arm64.apk');
        expect(pick(order, Abi.androidArm), 'app-v1.4.0-update-arm32.apk');
        expect(pick(order, Abi.androidX64), 'app-v1.4.0-x86_64.apk');
        expect(pick(order, Abi.androidIA32), 'app-v1.4.0-universal.apk');
      }
    });

    test('a copy is never taken for another processor', () {
      expect(pick(copies, Abi.androidX64), isNull);
      expect(pick(copies, Abi.androidIA32), isNull);
      expect(pick([copies[0]], Abi.androidArm), isNull);
      expect(pick([copies[1]], Abi.androidArm64), isNull);
    });

    test('a release without copies gives the processor APK', () {
      expect(pick(_apks, Abi.androidArm64), 'app-v1.4.0-arm64-v8a.apk');
      expect(pick(_apks, Abi.androidArm), 'app-v1.4.0-armeabi-v7a.apk');
    });

    test('no copy name holds an ABI name, so matching by ABI skips it', () {
      final abiNames = Abi.values.map(GithubUpdateService.abiName).nonNulls;
      expect(abiNames, containsAll(['arm64-v8a', 'armeabi-v7a']));
      for (final copy in copies) {
        for (final abi in abiNames) {
          expect(copy, isNot(contains(abi)));
        }
      }
      for (final abi in Abi.values) {
        final suffix = GithubUpdateService.updateApkSuffix(abi);
        if (suffix == null) continue;
        expect(copies.where((c) => c.endsWith(suffix)), hasLength(1));
      }
    });
  });

  group('check', () {
    test('a newer release with an APK is an update', () async {
      final r =
          await svc(answering(_release(tag: 'v1.4.0', assets: _apks))).check();
      final info = (r as UpdateAvailable).info;
      expect(info.version, '1.4.0');
      expect(info.downloadUrl, 'https://dl/app-v1.4.0-arm64-v8a.apk');
      expect(info.notes, contains('Faster startup'));
      expect(info.publishedAt, DateTime.utc(2027, 1, 2, 9).toLocal());
      expect(info.releaseUrl, 'https://github.com/o/r/releases/v1.4.0');
    });

    test('the same version is up to date', () async {
      final r = await svc(
        answering(_release(tag: 'v1.3.0', assets: _apks)),
      ).check();
      expect(r, isA<UpToDate>());
    });

    test('an older release is up to date', () async {
      final r = await svc(
        answering(_release(tag: 'v1.2.0', assets: _apks)),
        current: '1.3.0',
      ).check();
      expect(r, isA<UpToDate>());
    });

    test('a newer release without an APK yet says so', () async {
      final r = await svc(answering(_release(tag: 'v2.0.0'))).check();
      expect((r as UpdateCheckFailed).reason, contains('2.0.0'));
    });

    test('no release yet says so', () async {
      final r = await svc(answering('{}', status: 404)).check();
      expect((r as UpdateCheckFailed).reason, contains('No release'));
    });

    test('a server error is a failure, never up to date', () async {
      final r = await svc(answering('{}', status: 502)).check();
      expect((r as UpdateCheckFailed).reason, contains('502'));
    });

    test('an answer that cannot be read is a failure', () async {
      expect(await svc(answering('<html>')).check(), isA<UpdateCheckFailed>());
      expect(
        await svc(answering('{"tag_name": 3}')).check(),
        isA<UpdateCheckFailed>(),
      );
      expect(
        await svc(answering(_release(tag: 'latest'))).check(),
        isA<UpdateCheckFailed>(),
      );
    });

    test('a build version that cannot be compared is a failure', () async {
      final r = await svc(
        answering(_release(tag: 'v1.4.0', assets: _apks)),
        current: 'dev',
      ).check();
      expect(r, isA<UpdateCheckFailed>());
    });

    test('sends the API version and asks for JSON', () async {
      final c = answering(_release(tag: 'v1.3.0'));
      await svc(c).check();
      final h = c.requests.single.headers;
      expect(h['Accept'], 'application/vnd.github+json');
      expect(h['X-GitHub-Api-Version'], isNotNull);
      expect(h.containsKey('If-None-Match'), isFalse);
    });

    test('an unchanged release is confirmed by a free conditional request',
        () async {
      final cache = _MemoryCache();
      await svc(
        answering(
          _release(tag: 'v1.4.0', assets: _apks),
          headers: {'etag': 'W/"abc"'},
        ),
        cache: cache,
      ).check();
      final c = answering('', status: 304);
      final r = await svc(c, cache: cache).check();
      expect(c.requests.single.headers['If-None-Match'], 'W/"abc"');
      expect((r as UpdateAvailable).info.version, '1.4.0');
    });

    test('a 304 with nothing cached is a failure', () async {
      final r = await svc(answering('', status: 304)).check();
      expect(r, isA<UpdateCheckFailed>());
    });

    group("GitHub's limit", () {
      final reset = now.add(const Duration(minutes: 20));
      Map<String, String> limited() => {
            'x-ratelimit-remaining': '0',
            'x-ratelimit-reset': '${reset.millisecondsSinceEpoch ~/ 1000}',
          };

      test('says when to try again', () async {
        final r = await svc(
          answering('{}', status: 403, headers: limited()),
        ).check();
        expect((r as UpdateCheckFailed).reason, contains('21 minutes'));
      });

      test('a 429 is the same limit', () async {
        final r = await svc(
          answering('{}', status: 429, headers: limited()),
        ).check();
        expect((r as UpdateCheckFailed).reason, contains('limits'));
      });

      test('no request is made before the reset', () async {
        final cache = _MemoryCache();
        await svc(
          answering('{}', status: 403, headers: limited()),
          cache: cache,
        ).check();
        final c = answering(_release(tag: 'v1.4.0', assets: _apks));
        final r = await svc(c, cache: cache).check();
        expect(c.requests, isEmpty);
        expect(r, isA<UpdateCheckFailed>());
      });

      test('a cached release and its ETag survive the limit', () async {
        final cache = _MemoryCache()
          ..value = const ReleaseCache(etag: 'e', release: '{}');
        await svc(
          answering('{}', status: 403, headers: limited()),
          cache: cache,
        ).check();
        expect(cache.value.etag, 'e');
        expect(cache.value.release, '{}');
        expect(cache.value.limitedUntil, isNotNull);
      });

      test('a 403 that is not the limit is an error', () async {
        final r = await svc(answering('{}', status: 403)).check();
        expect((r as UpdateCheckFailed).reason, contains('403'));
      });

      test('checks again once the limit resets', () async {
        final cache = _MemoryCache()
          ..value = ReleaseCache(
            limitedUntil: now.subtract(const Duration(seconds: 1)),
          );
        final c = answering(_release(tag: 'v1.4.0', assets: _apks));
        final r = await svc(c, cache: cache).check();
        expect(c.requests, hasLength(1));
        expect(r, isA<UpdateAvailable>());
        expect(cache.value.limitedUntil, isNull);
      });
    });

    test('storage that cannot be read is a failure with its reason', () async {
      final c = answering(_release(tag: 'v1.4.0', assets: _apks));
      final r = await GithubUpdateService(
        owner: 'o',
        repo: 'r',
        client: c,
        currentVersion: () async => '1.3.0',
        cache: _BrokenStorage(failRead: true),
        now: () => now,
        abi: Abi.androidArm64,
      ).check();
      expect(r, isA<UpdateCheckFailed>());
      expect(updateCheckMessage(r), contains('Permission denied'));
      expect(c.requests, isEmpty);
    });

    test('storage that cannot be written is a failure with its reason',
        () async {
      final r = await GithubUpdateService(
        owner: 'o',
        repo: 'r',
        client: answering(_release(tag: 'v1.4.0', assets: _apks)),
        currentVersion: () async => '1.3.0',
        cache: _BrokenStorage(),
        now: () => now,
        abi: Abi.androidArm64,
      ).check();
      expect(r, isA<UpdateCheckFailed>());
      expect(updateCheckMessage(r), contains('No space left on device'));
    });

    test('no connection says so', () async {
      final c = _FakeClient((_) async => throw const SocketException('down'));
      final r = await svc(c).check();
      expect((r as UpdateCheckFailed).reason, contains('internet'));
    });

    test('a client error says GitHub could not be reached', () async {
      final c = _FakeClient((_) async => throw http.ClientException('reset'));
      final r = await svc(c).check();
      expect((r as UpdateCheckFailed).reason, contains('reset'));
    });

    test('a stalled connection gives up and says so', () {
      fakeAsync((async) {
        final c = _FakeClient((_) => Completer<http.Response>().future);
        UpdateCheck? r;
        svc(c).check().then((v) => r = v);
        async.elapse(
          GithubUpdateService.answerTimeout + const Duration(seconds: 1),
        );
        expect((r! as UpdateCheckFailed).reason, contains('in time'));
      });
    });
  });

  group('the cache file', () {
    test('round-trips through JSON', () {
      final c = ReleaseCache(
        etag: 'e',
        release: '{"tag_name":"v1"}',
        limitedUntil: DateTime.fromMillisecondsSinceEpoch(1000),
      );
      final back = ReleaseCache.fromJson(
        jsonDecode(jsonEncode(c.toJson())) as Map<String, Object?>,
      );
      expect(back.etag, 'e');
      expect(back.release, '{"tag_name":"v1"}');
      expect(back.limitedUntil, DateTime.fromMillisecondsSinceEpoch(1000));
    });
  });

  test('the Check now message says what happened', () {
    expect(updateCheckMessage(const UpToDate()), contains('latest'));
    expect(
      updateCheckMessage(
        const UpdateAvailable(
          UpdateInfo(
              version: '2.0.0', notes: '', downloadUrl: '', releaseUrl: ''),
        ),
      ),
      contains('2.0.0'),
    );
    expect(
      updateCheckMessage(const UpdateCheckFailed('No internet connection.')),
      "Couldn't check for updates. No internet connection.",
    );
  });
}
