import 'dart:io';

import 'package:flutter/services.dart';

/// Where the answer to the card is kept.
abstract interface class StarStore {
  /// Null when nothing was written.
  Future<String?> read();
  Future<void> write(String value);
}

/// A [StarStore] in a file in Android's no-backup directory. Android leaves
/// that directory out of cloud backups and device transfers whatever the
/// app's backup rules say, and an app's own backup files hold only the data
/// it puts in them.
final class NoBackupStarStore implements StarStore {
  const NoBackupStarStore();

  static const MethodChannel _channel = MethodChannel('core_star');

  Future<File> _file() async {
    final directory = await _channel.invokeMethod<String>('noBackupDirectory');
    return File('${directory!}/star_card');
  }

  @override
  Future<String?> read() async {
    final file = await _file();
    // [write] replaces the file in one rename, so it always holds a whole
    // value.
    return await file.exists() ? file.readAsString() : null;
  }

  @override
  Future<void> write(String value) async {
    final file = await _file();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(value, flush: true);
    await tmp.rename(file.path);
  }
}
