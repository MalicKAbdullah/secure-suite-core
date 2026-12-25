import 'package:core_star/core_star.dart';
import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core_ui/test/gallery/gallery_support.dart';
import 'support.dart';

void main() {
  for (final (name, accent) in [
    ('openlock', AppAccents.openlock),
    ('reflect', AppAccents.reflect),
    ('tessera', AppAccents.tessera),
  ]) {
    for (final scale in [1.0, 2.0]) {
      for (final second in [false, true]) {
        final board = 'star-$name-320dp-${scale.toInt()}x-'
            '${second ? 'second' : 'first'}';
        testWidgets(board, skip: galleryOut == null, (tester) async {
          await loadGalleryFonts();
          final phone = Phone();
          if (second) {
            phone.store.value = StarPostponed(phone.installed).encode();
          }
          // One prompt per pane, both loaded before the frame.
          final prompts = [phone.start(), phone.start()];
          for (final prompt in prompts) {
            await prompt.load();
          }
          var pane = 0;
          await renderBoard(
            tester,
            board,
            () {
              final prompt = prompts[pane++];
              return Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.gutter),
                    children: [
                      StarCard(prompt: prompt, ready: true),
                      RowGroup(children: [StarTile(prompt: prompt)]),
                    ],
                  ),
                ),
              );
            },
            accent: accent,
            width: 320,
            height: scale == 1 ? 340 : 560,
          );
        });
      }
    }
  }
}
