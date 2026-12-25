import 'package:core_star/src/star_prompt.dart';
import 'package:core_star/src/star_rule.dart';
import 'package:core_star/src/star_tile.dart';
import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';

/// The request for a GitHub star, inline on a home screen. It takes no space
/// until it is due, and carries its own gap to what follows.
final class StarCard extends StatefulWidget {
  const StarCard({required this.prompt, required this.ready, super.key});

  final StarPrompt prompt;

  /// The app is doing its job for this user and nothing else on this screen
  /// needs attention.
  final bool ready;

  @override
  State<StarCard> createState() => _StarCardState();
}

class _StarCardState extends State<StarCard> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.prompt.load();
  }

  @override
  void didUpdateWidget(StarCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.prompt != widget.prompt) widget.prompt.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Days may have passed while the app was away.
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  Future<void> _star() async {
    // Read before the await: the screen can be gone once the link is open.
    final prompt = widget.prompt;
    final messenger = ScaffoldMessenger.of(context);
    if (!await prompt.star()) showCannotOpen(messenger, prompt.project);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.prompt,
        builder: (context, _) {
          final showing = widget.prompt.showing(ready: widget.ready);
          return showing == null ? const SizedBox.shrink() : _card(showing);
        },
      );

  Widget _card(StarShowing showing) {
    final c = SuiteColors.of(context);
    // A group of its own, so a screen reader never runs its text together with
    // what is around it.
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.smd),
        child: VaultCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                container: true,
                child: Text(
                  '${widget.prompt.project.appName} is free, with no ads or '
                  'tracking.',
                  style: AppTextStyles.h4.copyWith(color: c.textPrimary),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                container: true,
                child: Text(
                  "If it's been useful, a GitHub star helps other people find "
                  'it.',
                  style:
                      AppTextStyles.bodyMedium.copyWith(color: c.textSecondary),
                ),
              ),
              const SizedBox(height: AppSpacing.smd),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                spacing: AppSpacing.sm,
                overflowSpacing: AppSpacing.sm,
                children: [
                  switch (showing) {
                    StarShowing.first => TextButton(
                        onPressed: widget.prompt.postpone,
                        child: const Text('Not now'),
                      ),
                    StarShowing.second => TextButton(
                        onPressed: widget.prompt.decline,
                        child: const Text('No thanks'),
                      ),
                  },
                  FilledButton(
                    onPressed: _star,
                    // Room around the label when large text wraps it.
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.sm,
                      ),
                    ),
                    child: const Text(
                      'Star on GitHub',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
