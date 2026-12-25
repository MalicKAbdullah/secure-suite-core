import 'dart:io';

import 'package:core_star/core_star.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  late Phone phone;

  setUp(() => phone = Phone());

  Future<StarPrompt> start() async {
    final prompt = phone.start();
    await prompt.load();
    return prompt;
  }

  Future<StarShowing?> showingAfterRestart() async =>
      (await start()).showing(ready: true);

  test('nothing is due before it has loaded', () {
    expect(phone.start().showing(ready: true), isNull);
  });

  test('"Not now" then "No thanks", across restarts', () async {
    final first = await start();
    expect(first.showing(ready: true), StarShowing.first);
    await first.postpone();
    expect(first.showing(ready: true), isNull);

    phone.pass(const Duration(days: 6, hours: 23));
    expect(await showingAfterRestart(), isNull);
    phone.pass(const Duration(hours: 1));
    final second = await start();
    expect(second.showing(ready: true), StarShowing.second);

    await second.decline();
    phone.pass(const Duration(days: 365));
    expect(await showingAfterRestart(), isNull);
    phone.now = DateTime(2000);
    expect(await showingAfterRestart(), isNull);
  });

  test('starring finishes the card once the page has opened', () async {
    final prompt = await start();
    expect(await prompt.star(), isTrue);
    expect(phone.opened, [project.page]);
    expect(prompt.showing(ready: true), isNull);
    expect(await showingAfterRestart(), isNull);
  });

  test('a page that cannot open leaves the card', () async {
    phone.canOpen = false;
    final prompt = await start();
    expect(await prompt.star(), isFalse);
    expect(prompt.showing(ready: true), StarShowing.first);
    expect(phone.store.value, isNull);
  });

  test('opening the page from elsewhere is not an answer', () async {
    final prompt = await start();
    expect(await prompt.openPage(), isTrue);
    expect(phone.store.value, isNull);
  });

  test('the store is a file in the no-backup directory', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final directory = await Directory.systemTemp.createTemp('core_star');
    addTearDown(() => directory.delete(recursive: true));
    const channel = MethodChannel('core_star');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'noBackupDirectory');
      return directory.path;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    const store = NoBackupStarStore();
    expect(await store.read(), isNull);
    await store.write('finished');
    expect(await const NoBackupStarStore().read(), 'finished');
    expect(
      directory.listSync().map((f) => f.path),
      ['${directory.path}/star_card'],
    );
  });
}
