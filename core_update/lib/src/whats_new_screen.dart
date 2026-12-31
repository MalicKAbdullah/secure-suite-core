import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:core_update/src/whats_new.dart';
import 'package:flutter/material.dart';

/// What changed, for the people who use the app: one group per version.
final class WhatsNewScreen extends StatelessWidget {
  const WhatsNewScreen({required this.versions, this.onUpdate, super.key});

  final List<VersionNews> versions;

  /// Set while [versions] is an update to install: shows "Update now".
  final VoidCallback? onUpdate;

  @override
  Widget build(BuildContext context) {
    final onUpdate = this.onUpdate;
    return Scaffold(
      appBar: AppBar(title: const Text("What's new")),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.gutter,
                0,
                AppSpacing.gutter,
                AppSpacing.xl,
              ),
              itemCount: versions.length,
              itemBuilder: (context, i) => _Version(versions[i]),
            ),
          ),
        ),
      ),
      bottomNavigationBar: onUpdate == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.gutter,
                  AppSpacing.smd,
                  AppSpacing.gutter,
                  AppSpacing.md,
                ),
                child: FilledButton(
                  onPressed: onUpdate,
                  child: const Text('Update now'),
                ),
              ),
            ),
    );
  }
}

class _Version extends StatelessWidget {
  const _Version(this.news);

  final VersionNews news;

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    final date = news.date;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Version ${news.version}',
          trailing: date == null
              ? null
              : Text(
                  MaterialLocalizations.of(context).formatShortDate(date),
                  style: AppTextStyles.label.copyWith(color: c.textSecondary),
                ),
        ),
        for (final MapEntry(key: kind, value: items)
            in news.changes.entries) ...[
          if (kind != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xs,
                AppSpacing.xs,
                AppSpacing.xs,
                AppSpacing.sm,
              ),
              child: Text(
                kind.label,
                style: AppTextStyles.label.copyWith(color: c.textSecondary),
              ),
            ),
          RowGroup(
            separatorIndent: AppSpacing.md,
            children: [for (final item in items) _Item(item)],
          ),
          const SizedBox(height: AppSpacing.smd),
        ],
      ],
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.item);

  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    final title = item.title;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.smd,
      ),
      child: Column(
        // RowGroup centres a row narrower than the group.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Text(
              title,
              style: AppTextStyles.labelStrong.copyWith(color: c.textPrimary),
            ),
            const SizedBox(height: AppSpacing.xxs),
          ],
          Text(
            item.text,
            style: AppTextStyles.bodySmall.copyWith(
              color: title == null ? c.textPrimary : c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens the history an app ships in [asset], so it reads without a network.
Future<void> openWhatsNew(BuildContext context, String asset) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final history =
      WhatsNew.history(await DefaultAssetBundle.of(context).loadString(asset));
  await navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => WhatsNewScreen(versions: history),
    ),
  );
}
