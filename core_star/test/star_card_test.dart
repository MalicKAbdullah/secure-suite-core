import 'package:core_star/core_star.dart';
import 'package:core_theme/core_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core_ui/test/gallery/gallery_support.dart';
import 'support.dart';

const _title = 'Example is free, with no ads or tracking.';
const _body = "If it's been useful, a GitHub star helps other people find it.";

const _accents = {
  'budgetly': AppAccents.budgetly,
  'vaultly': AppAccents.vaultly,
  'openlock': AppAccents.openlock,
  'reflect': AppAccents.reflect,
  'ledgerly': AppAccents.ledgerly,
  'dosewise': AppAccents.dosewise,
  'tessera': AppAccents.tessera,
};

Finder _button(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );

void main() {
  late Phone phone;

  // Real fonts, so that sizes and overflows are the ones a phone would have.
  setUpAll(loadGalleryFonts);
  setUp(() => phone = Phone());

  Future<void> pump(
    WidgetTester tester, {
    bool ready = true,
    AppAccent accent = AppAccents.openlock,
    Brightness brightness = Brightness.light,
    double textScale = 1,
    double width = 390,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 900);
    addTearDown(tester.view.reset);
    final prompt = phone.start();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(brightness, accent: accent),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.gutter),
            children: [
              StarCard(prompt: prompt, ready: ready),
              StarTile(prompt: prompt),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(_button(label));
    await tester.pumpAndSettle();
  }

  testWidgets('the first showing, then the second after "Not now"',
      (tester) async {
    await pump(tester);
    expect(find.text(_title), findsOneWidget);
    expect(find.text(_body), findsOneWidget);
    expect(find.text('No thanks'), findsNothing);
    await tap(tester, 'Not now');
    expect(find.text(_title), findsNothing);

    phone.pass(const Duration(days: 7));
    await pump(tester);
    expect(find.text('Not now'), findsNothing);
    await tap(tester, 'No thanks');
    expect(find.text(_title), findsNothing);
    phone.pass(const Duration(days: 365));
    await pump(tester);
    expect(find.text(_title), findsNothing);
  });

  testWidgets('resuming after 7 days brings the second showing',
      (tester) async {
    await pump(tester);
    await tap(tester, 'Not now');
    phone.pass(const Duration(days: 7));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('No thanks'), findsOneWidget);
  });

  testWidgets('its text is read on its own, not with its neighbours',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final prompt = phone.start();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(Brightness.light, accent: AppAccents.openlock),
        // As on a home screen: the card shares a list item with what follows.
        home: Scaffold(
          body: ListView(
            children: [
              Column(
                children: [
                  StarCard(prompt: prompt, ready: true),
                  const Text('Neighbour'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final text in [_title, _body, 'Neighbour']) {
      expect(tester.getSemantics(find.text(text)).label, text);
    }
    semantics.dispose();
  });

  testWidgets('nothing while the app is not ready', (tester) async {
    await pump(tester, ready: false);
    expect(find.text(_title), findsNothing);
    expect(find.text('Star on GitHub'), findsOneWidget); // The row.
  });

  testWidgets('"Star on GitHub" opens the page and finishes the card',
      (tester) async {
    await pump(tester);
    await tap(tester, 'Star on GitHub');
    expect(phone.opened, [project.page]);
    expect(find.text(_title), findsNothing);
    await pump(tester);
    expect(find.text(_title), findsNothing);
  });

  testWidgets('the row opens the page and leaves the card', (tester) async {
    await pump(tester);
    await tester.tap(find.byType(StarTile));
    await tester.pumpAndSettle();
    expect(phone.opened, [project.page]);
    expect(find.text(_title), findsOneWidget);
  });

  for (final (name, finder) in [
    ('card', find.widgetWithText(FilledButton, 'Star on GitHub')),
    ('row', find.byType(StarTile)),
  ]) {
    testWidgets('the $name says so when the page cannot open', (tester) async {
      phone.canOpen = false;
      await pump(tester);
      await tester.tap(finder);
      await tester.pumpAndSettle();
      expect(find.textContaining('github.com/o/example'), findsOneWidget);
      expect(find.text(_title), findsOneWidget);
    });
  }

  for (final MapEntry(key: name, value: accent) in _accents.entries) {
    testWidgets('$name: fits and can be tapped, light and dark, large text',
        (tester) async {
      final semantics = tester.ensureSemantics();
      for (final brightness in Brightness.values) {
        for (final scale in [1.0, 2.0]) {
          for (final second in [false, true]) {
            phone = Phone();
            if (second) {
              phone.store.value = StarPostponed(phone.installed).encode();
            }
            await pump(
              tester,
              accent: accent,
              brightness: brightness,
              textScale: scale,
              width: 320,
            );
            final reason = '$brightness, text $scale, second $second';
            expect(tester.takeException(), isNull, reason: reason);
            for (final label in [
              second ? 'No thanks' : 'Not now',
              'Star on GitHub',
            ]) {
              final button = _button(label);
              final size = tester.getSize(button);
              expect(size.height, greaterThanOrEqualTo(48), reason: reason);
              expect(size.width, greaterThanOrEqualTo(48), reason: reason);
              final rect = tester.getRect(button);
              expect(rect.left, greaterThanOrEqualTo(0), reason: reason);
              expect(rect.right, lessThanOrEqualTo(320), reason: reason);
              // A wrapped label keeps clear of the button's edges.
              final text = tester.getRect(find.descendant(
                of: button,
                matching: find.text(label),
              ));
              expect(rect.deflate(4).contains(text.topLeft), isTrue,
                  reason: reason);
              expect(rect.deflate(4).contains(text.bottomRight), isTrue,
                  reason: reason);
            }
            await expectLater(
                tester, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(
                tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(textContrastGuideline));
          }
        }
      }
      semantics.dispose();
    });
  }
}
