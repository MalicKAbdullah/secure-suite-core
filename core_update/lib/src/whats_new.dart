/// The kinds of change a version can bring, in the order they are shown.
enum NewsKind {
  added('New'),
  improved('Improved'),
  fixed('Fixed');

  const NewsKind(this.label);

  final String label;
}

/// One change a user would notice: a line of plain text, with a [title] when
/// it introduces something by name.
final class NewsItem {
  const NewsItem(this.text, {this.title});

  final String? title;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is NewsItem && other.title == title && other.text == text;

  @override
  int get hashCode => Object.hash(title, text);

  @override
  String toString() => title == null ? text : '$title: $text';
}

/// What one version brought.
final class VersionNews {
  const VersionNews({required this.version, required this.changes, this.date});

  final String version;

  /// The day it came out.
  final DateTime? date;

  /// Only the kinds this version has. Changes listed under no kind are at
  /// null.
  final Map<NewsKind?, List<NewsItem>> changes;
}

/// Reads and checks the "What's new" text of an app. The history it ships and
/// its release pages share one format, described in docs/WHATS_NEW.md.
abstract final class WhatsNew {
  /// The heading of the part of a release page meant for users.
  static const releaseHeading = "What's new";

  static final _titled = RegExp(r'^\*\*(.+?)\*\*:?\s*(.*)$');
  static final _version = RegExp(r'^(\d+\.\d+\.\d+) \((\d{4}-\d{2}-\d{2})\)$');

  /// The changes on a release page; empty when it has no part for users.
  static Map<NewsKind?, List<NewsItem>> ofRelease(String body) => {
        for (final (heading, changes) in _sections(body))
          if (heading == releaseHeading) ...changes,
      };

  /// An app's own history, newest first.
  static List<VersionNews> history(String markdown) => [
        for (final (heading, changes) in _sections(markdown))
          if (_version.firstMatch(heading) case final match?)
            VersionNews(
              version: match[1]!,
              date: DateTime.parse(match[2]!),
              changes: changes,
            )
          else
            throw FormatException('Not a version and its date', heading),
      ];

  /// The text app stores show for [news]: the same words without Markdown.
  static String storeText(VersionNews news) => [
        for (final MapEntry(key: kind, value: items) in news.changes.entries)
          [if (kind != null) kind.label, for (final i in items) '- $i']
              .join('\n'),
      ].join('\n\n');

  /// What is wrong with an app's [history] for the release of [version], whose
  /// store text is [store]. Each app tests that this is empty.
  static List<String> problems({
    required String history,
    required String version,
    required String store,
  }) {
    final versions = WhatsNew.history(history);
    final latest = versions.first;
    return [
      if (latest.version != version)
        'The newest entry is ${latest.version}, the app is $version.',
      if (storeText(latest) != store.trim())
        'The store text differs. It should be:\n${storeText(latest)}',
      for (final v in versions) ...[
        if (v.changes.isEmpty) '${v.version} lists no change.',
        if (v.changes.containsKey(null))
          '${v.version} has changes outside New, Improved and Fixed.',
        if (!_inOrder(v.changes.keys))
          '${v.version} is not in the order New, Improved, Fixed.',
      ],
    ];
  }

  static bool _inOrder(Iterable<NewsKind?> kinds) {
    final order = [for (final k in kinds) k?.index ?? -1];
    return order.join() == (order.toList()..sort()).join();
  }

  static List<(String, Map<NewsKind?, List<NewsItem>>)> _sections(
    String markdown,
  ) {
    final sections = <(String, Map<NewsKind?, List<NewsItem>>)>[];
    NewsKind? kind;
    for (final raw in markdown.split('\n')) {
      final line = raw.trim();
      if (line.startsWith('## ')) {
        sections.add((line.substring(3).trim(), {}));
        kind = null;
      } else if (line.startsWith('### ')) {
        final label = line.substring(4).trim();
        kind = NewsKind.values.where((k) => k.label == label).firstOrNull;
      } else if (line.startsWith('- ') && sections.isNotEmpty) {
        (sections.last.$2[kind] ??= []).add(_item(line.substring(2).trim()));
      }
    }
    return sections;
  }

  static NewsItem _item(String line) => switch (_titled.firstMatch(line)) {
        final match? => NewsItem(match[2]!, title: match[1]),
        null => NewsItem(line),
      };
}
