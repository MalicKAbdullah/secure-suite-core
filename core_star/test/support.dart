import 'package:core_star/core_star.dart';

const project = StarProject(appName: 'Example', owner: 'o', repo: 'example');

/// A store that survives the prompts made over it, as a phone's does restarts.
final class MemoryStarStore implements StarStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;
}

/// One phone: its store, clock and whether a link can be opened.
final class Phone {
  final installed = DateTime(2026, 6, 1, 12);
  late DateTime now = installed.add(const Duration(days: 20));
  final store = MemoryStarStore();
  final opened = <Uri>[];
  bool canOpen = true;

  /// A new prompt is the app started again.
  StarPrompt start() => StarPrompt(
        project,
        store: store,
        installTime: () async => installed,
        now: () => now,
        launch: (link) async {
          if (canOpen) opened.add(link);
          return canOpen;
        },
      );

  void pass(Duration time) => now = now.add(time);
}
