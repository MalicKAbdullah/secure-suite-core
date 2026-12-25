import 'package:core_star/src/star_project.dart';
import 'package:core_star/src/star_prompt.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';

/// The permanent "Star on GitHub" Settings row.
final class StarTile extends StatelessWidget {
  const StarTile({required this.prompt, super.key});

  final StarPrompt prompt;

  @override
  Widget build(BuildContext context) => SettingsTile(
        icon: Icons.star_outline_rounded,
        title: 'Star on GitHub',
        showChevron: false,
        onTap: () async {
          final messenger = ScaffoldMessenger.of(context);
          if (!await prompt.openPage()) {
            showCannotOpen(messenger, prompt.project);
          }
        },
      );
}

/// Says where the page is, for a phone with nothing to open it.
void showCannotOpen(ScaffoldMessengerState messenger, StarProject project) {
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        "Couldn't open the link. Visit "
        '${project.page.host}${project.page.path} in a browser.',
      ),
    ),
  );
}
