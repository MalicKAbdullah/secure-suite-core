import 'dart:async';

import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:core_update/core_update.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _page = '''
## What's new

### New

- **Lend mode**: Hand over your phone.

### Fixed

- Long lists scroll smoothly.

## Which file to download

- `arm64-v8a`: most phones.
''';

const _changes = {
  NewsKind.added: [NewsItem('Hand over your phone.', title: 'Lend mode')],
  NewsKind.fixed: [NewsItem('Long lists scroll smoothly.')],
};

const _history = '''
## 1.17.0 (2027-01-02)

### New

- **Lend mode**: Hand over your phone.

### Fixed

- Long lists scroll smoothly.

## 1.16.3 (2026-12-31)

### Improved

- First
''';

const _store = '''
New
- Lend mode: Hand over your phone.

Fixed
- Long lists scroll smoothly.
''';

UpdateInfo _info(String notes) => UpdateInfo(
      version: '1.17.0',
      notes: notes,
      downloadUrl: '',
      releaseUrl: '',
      publishedAt: DateTime(2027, 1, 2),
    );

class _Bundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(Uint8List.fromList(_history.codeUnits));
}

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(Brightness.light),
        home: Scaffold(body: child),
      ),
    );

void main() {
  test("a release page's changes stop at its next heading", () {
    expect(WhatsNew.ofRelease(_page), _changes);
  });

  test('a page with Windows line ends reads the same', () {
    expect(WhatsNew.ofRelease(_page.replaceAll('\n', '\r\n')), _changes);
  });

  test('a page without the part for users has no changes', () {
    expect(WhatsNew.ofRelease("## What's Changed\n* A by @b"), isEmpty);
    expect(WhatsNew.ofRelease(''), isEmpty);
  });

  test('changes under no kind are kept', () {
    expect(WhatsNew.ofRelease("## What's new\n- A"), {
      null: const [NewsItem('A')],
    });
  });

  test('a history gives each version its date and changes', () {
    final [latest, earlier] = WhatsNew.history(_history);
    expect((latest.version, latest.date), ('1.17.0', DateTime(2027, 1, 2)));
    expect(latest.changes, _changes);
    expect(earlier.version, '1.16.3');
    expect(earlier.changes, {
      NewsKind.improved: const [NewsItem('First')],
    });
  });

  test('a version without a date is refused', () {
    expect(() => WhatsNew.history('## 1.0.0\n- A'), throwsFormatException);
  });

  group('problems', () {
    List<String> problems({
      String history = _history,
      String version = '1.17.0',
      String store = _store,
    }) =>
        WhatsNew.problems(history: history, version: version, store: store);

    test('none for a history in the format', () => expect(problems(), isEmpty));

    test('the app has a version the history lacks', () {
      expect(problems(version: '1.18.0').single, contains('1.18.0'));
    });

    test('the store text says something else', () {
      expect(problems(store: 'Other').single, contains('Lend mode'));
    });

    test('changes outside the kinds, or out of order', () {
      expect(
        problems(history: '$_history\n## 1.1.0 (2026-01-01)\n- A').single,
        contains('outside'),
      );
      expect(
        problems(
          history: '$_history\n## 1.1.0 (2026-01-01)\n'
              '### Fixed\n- A\n### New\n- B',
        ).single,
        contains('order'),
      );
    });

    test('a version with no change', () {
      expect(
        problems(history: '$_history\n## 1.1.0 (2026-01-01)').single,
        contains('no change'),
      );
    });
  });

  testWidgets('the card stays small and opens the changes', (tester) async {
    final download = Completer<void>();
    var updates = 0;
    await _pump(
      tester,
      UpdateBanner(
        info: _info(_page),
        onUpdate: () {
          updates++;
          return download.future;
        },
        onDismiss: () {},
      ),
    );
    expect(find.text('Lend mode'), findsNothing);

    await tester.tap(find.text("See what's new"));
    await tester.pumpAndSettle();
    expect(find.text('Version 1.17.0'), findsOneWidget);
    expect(find.text('Jan 2, 2027'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);
    expect(find.text('Improved'), findsNothing);
    expect(find.text('Lend mode'), findsOneWidget);
    expect(find.textContaining('arm64'), findsNothing);

    await tester.tap(find.text('Update now'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(updates, 1);
    expect(find.text('Lend mode'), findsNothing);
    expect(find.text('Downloading the update…'), findsOneWidget);

    download.complete();
    await tester.pumpAndSettle();
    expect(find.text("See what's new"), findsOneWidget);
  });

  testWidgets('a release without changes for users offers no page',
      (tester) async {
    await _pump(
      tester,
      UpdateBanner(info: _info(''), onUpdate: () async {}, onDismiss: () {}),
    );
    expect(find.text("See what's new"), findsNothing);
    expect(find.text('A new version is ready to install.'), findsOneWidget);
  });

  testWidgets('the shipped history opens without an update button',
      (tester) async {
    await _pump(
      tester,
      DefaultAssetBundle(
        bundle: _Bundle(),
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => openWhatsNew(context, 'assets/whats_new.md'),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Version 1.17.0'), findsOneWidget);
    expect(find.text('Version 1.16.3'), findsOneWidget);
    expect(find.text('Update now'), findsNothing);
    // Short and long lines start at the same place.
    final starts = {
      for (final item in find
          .descendant(
            of: find.byType(RowGroup),
            matching: find.byType(Text),
          )
          .evaluate())
        tester.getTopLeft(find.byWidget(item.widget)).dx,
    };
    expect(starts, hasLength(1));
  });
}
