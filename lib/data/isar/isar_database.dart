import 'dart:io';

import 'package:isar_community/isar.dart';

import '../persistence/directory_provider.dart';
import '../persistence/persistence_constants.dart';
import 'entities/exercise_log_entity.dart';
import 'entities/reminder_settings_entity.dart';
import 'entities/user_preferences_entity.dart';

/// Owns Isar open/close lifecycle and database path resolution.
class IsarDatabase {
  IsarDatabase({
    required DirectoryProvider directoryProvider,
    this.databaseName = PersistenceConstants.isarDatabaseName,
  }) : _directoryProvider = directoryProvider;

  final DirectoryProvider _directoryProvider;
  final String databaseName;

  Isar? _isar;
  Future<Isar>? _openFuture;

  /// Opens and memoizes the Isar instance for this process.
  Future<Isar> open() async {
    final existing = _isar;
    if (existing != null && existing.isOpen) {
      return existing;
    }

    final inFlight = _openFuture;
    if (inFlight != null) {
      return inFlight;
    }

    final future = _openInternal();
    _openFuture = future;
    try {
      return await future;
    } finally {
      if (identical(_openFuture, future)) {
        _openFuture = null;
      }
    }
  }

  Future<Isar> _openInternal() async {
    final baseDir = await _directoryProvider.getApplicationSupportDirectory();
    final appDir = Directory(
      '${baseDir.path}/${PersistenceConstants.appDirectoryName}',
    );
    if (!await appDir.exists()) {
      await appDir.create(recursive: true);
    }

    final isar = await Isar.open(
      <CollectionSchema<dynamic>>[
        ExerciseLogEntitySchema,
        ReminderSettingsEntitySchema,
        UserPreferencesEntitySchema,
      ],
      name: databaseName,
      directory: appDir.path,
      inspector: false,
    );
    _isar = isar;
    return isar;
  }

  /// Closes the memoized Isar instance if it is currently open.
  Future<void> close({bool deleteFromDisk = false}) async {
    final current = _isar;
    _isar = null;
    _openFuture = null;
    if (current == null) return;

    if (current.isOpen) {
      await current.close(deleteFromDisk: deleteFromDisk);
    }
  }
}
