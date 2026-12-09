
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

import 'operation_models.dart';

enum RecoveryPhase {
  prepared,
  staging,
  staged,
  backupPending,
  backupCreated,
  publishing,
  published,
  verifying,
  verified,
  sourceRemovalPending,
  sourceRemoved,
  cleanupPending,
  completed,
  rolledBack,
  needsAttention,
}

class OperationRecoveryRecord {
  final String id;
  final String operationId;

  final OperationType type;
  final OperationBackend backend;

  final String sourcePath;
  final String destinationPath;

  final String? stagingPath;
  final String? backupPath;
  final String? workspacePath;

  final bool isDirectory;

  final RecoveryPhase phase;

  final DateTime createdAt;
  final DateTime updatedAt;

  final String? message;

  const OperationRecoveryRecord({
    required this.id,
    required this.operationId,
    required this.type,
    required this.backend,
    required this.sourcePath,
    required this.destinationPath,
    required this.isDirectory,
    required this.phase,
    required this.createdAt,
    required this.updatedAt,
    this.stagingPath,
    this.backupPath,
    this.workspacePath,
    this.message,
  });

  bool get isTerminal {
    return phase == RecoveryPhase.completed ||
        phase == RecoveryPhase.rolledBack;
  }

  bool get requiresAttention => !isTerminal;

  OperationRecoveryRecord copyWith({
    RecoveryPhase? phase,
    String? stagingPath,
    String? backupPath,
    String? workspacePath,
    String? message,
  }) {
    return OperationRecoveryRecord(
      id: id,
      operationId: operationId,
      type: type,
      backend: backend,
      sourcePath: sourcePath,
      destinationPath: destinationPath,
      isDirectory: isDirectory,
      phase: phase ?? this.phase,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
      stagingPath: stagingPath ?? this.stagingPath,
      backupPath: backupPath ?? this.backupPath,
      workspacePath:
          workspacePath ?? this.workspacePath,
      message: message ?? this.message,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'operationId': operationId,
      'type': type.name,
      'backend': backend.name,
      'sourcePath': sourcePath,
      'destinationPath': destinationPath,
      'stagingPath': stagingPath,
      'backupPath': backupPath,
      'workspacePath': workspacePath,
      'isDirectory': isDirectory,
      'phase': phase.name,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'message': message,
    };
  }

  factory OperationRecoveryRecord.fromJson(
    Map<String, dynamic> data,
  ) {
    return OperationRecoveryRecord(
      id: data['id'] as String,
      operationId: data['operationId'] as String,
      type: OperationType.values.byName(
        data['type'] as String,
      ),
      backend: OperationBackend.values.byName(
        data['backend'] as String,
      ),
      sourcePath: data['sourcePath'] as String,
      destinationPath:
          data['destinationPath'] as String,
      stagingPath: data['stagingPath'] as String?,
      backupPath: data['backupPath'] as String?,
      workspacePath:
          data['workspacePath'] as String?,
      isDirectory: data['isDirectory'] as bool,
      phase: RecoveryPhase.values.byName(
        data['phase'] as String,
      ),
      createdAt: DateTime.parse(
        data['createdAt'] as String,
      ),
      updatedAt: DateTime.parse(
        data['updatedAt'] as String,
      ),
      message: data['message'] as String?,
    );
  }
}

class OperationRecoveryJournal {
  static const int _schemaVersion = 1;

  static final Random _random = Random.secure();

  static final OperationRecoveryJournal instance =
      OperationRecoveryJournal._();

  OperationRecoveryJournal._();

  final Map<String, OperationRecoveryRecord>
      _records = {};

  Future<void> _pending = Future<void>.value();

  bool _initialized = false;

  bool get isInitialized => _initialized;

  List<OperationRecoveryRecord> get records {
    final values = _records.values.toList()
      ..sort(
        (a, b) => b.updatedAt.compareTo(a.updatedAt),
      );

    return List.unmodifiable(values);
  }

  List<OperationRecoveryRecord> get pendingRecords {
    return List.unmodifiable(
      records.where(
        (record) => record.requiresAttention,
      ),
    );
  }

  OperationRecoveryRecord? recordById(String id) {
    return _records[id];
  }

  Future<T> _serialize<T>(
    Future<T> Function() action,
  ) {
    final task = _pending.then(
      (_) => action(),
    );

    _pending = task.then<void>(
      (_) {},
      onError: (
        Object error,
        StackTrace stackTrace,
      ) {},
    );

    return task;
  }

  Future<Directory> _getDirectory() async {
    final support =
        await getApplicationSupportDirectory();

    final directory = Directory(
      '${support.path}${Platform.pathSeparator}'
      'operation_recovery',
    );

    await directory.create(recursive: true);

    return directory;
  }

  Future<File> _getFile() async {
    final directory = await _getDirectory();

    return File(
      '${directory.path}${Platform.pathSeparator}'
      'recovery_journal.json',
    );
  }

  Future<void> initialize() {
    return _serialize(() async {
      if (_initialized) return;

      final restored = await _load();

      _records
        ..clear()
        ..addAll(restored);

      _initialized = true;
    });
  }

  void _ensureInitialized() {
    if (!_initialized) {
      throw StateError(
        'Recovery journal has not been initialized.',
      );
    }
  }

  String _generateId() {
    String id;

    do {
      final timestamp =
          DateTime.now().microsecondsSinceEpoch;

      final randomValue =
          _random.nextInt(0x7FFFFFFF);

      id = '${timestamp}_$randomValue';
    } while (_records.containsKey(id));

    return id;
  }

  Future<OperationRecoveryRecord> begin({
    required String operationId,
    required OperationType type,
    required OperationBackend backend,
    required String sourcePath,
    required String destinationPath,
    required bool isDirectory,
    String? stagingPath,
    String? backupPath,
    String? workspacePath,
  }) {
    return _serialize(() async {
      _ensureInitialized();

      final now = DateTime.now();

      final record = OperationRecoveryRecord(
        id: _generateId(),
        operationId: operationId,
        type: type,
        backend: backend,
        sourcePath: sourcePath,
        destinationPath: destinationPath,
        isDirectory: isDirectory,
        phase: RecoveryPhase.prepared,
        createdAt: now,
        updatedAt: now,
        stagingPath: stagingPath,
        backupPath: backupPath,
        workspacePath: workspacePath,
      );

      final updated =
          Map<String, OperationRecoveryRecord>.from(
        _records,
      );

      updated[record.id] = record;

      await _save(updated);

      _records[record.id] = record;

      return record;
    });
  }

  Future<OperationRecoveryRecord> update({
    required String id,
    required RecoveryPhase phase,
    String? stagingPath,
    String? backupPath,
    String? workspacePath,
    String? message,
  }) {
    return _serialize(() async {
      _ensureInitialized();

      final existing = _records[id];

      if (existing == null) {
        throw StateError(
          'Recovery record was not found.',
        );
      }

      if (existing.isTerminal) {
        throw StateError(
          'A completed recovery record '
          'cannot be modified.',
        );
      }

      final record = existing.copyWith(
        phase: phase,
        stagingPath: stagingPath,
        backupPath: backupPath,
        workspacePath: workspacePath,
        message: message,
      );

      final updated =
          Map<String, OperationRecoveryRecord>.from(
        _records,
      );

      updated[id] = record;

      await _save(updated);

      _records[id] = record;

      return record;
    });
  }

  Future<OperationRecoveryRecord> complete(
    String id,
  ) {
    return update(
      id: id,
      phase: RecoveryPhase.completed,
    );
  }

  Future<OperationRecoveryRecord> markRolledBack(
    String id, {
    String? message,
  }) {
    return update(
      id: id,
      phase: RecoveryPhase.rolledBack,
      message: message,
    );
  }

  Future<OperationRecoveryRecord> markNeedsAttention(
    String id, {
    required String message,
  }) {
    return update(
      id: id,
      phase: RecoveryPhase.needsAttention,
      message: message,
    );
  }

  Future<void> removeCompletedRecords() {
    return _serialize(() async {
      _ensureInitialized();

      final updated =
          Map<String, OperationRecoveryRecord>.from(
        _records,
      );

      updated.removeWhere(
        (_, record) => record.isTerminal,
      );

      await _save(updated);

      _records
        ..clear()
        ..addAll(updated);
    });
  }

  Future<void> _save(
    Map<String, OperationRecoveryRecord> records,
  ) async {
    final file = await _getFile();

    final temporary = File('${file.path}.tmp');
    final backup = File('${file.path}.bak');

    final data = jsonEncode({
      'schemaVersion': _schemaVersion,
      'savedAt': DateTime.now().toIso8601String(),
      'records': records.values
          .map((record) => record.toJson())
          .toList(),
    });

    await temporary.writeAsString(
      data,
      flush: true,
    );

    try {
      if (await file.exists()) {
        if (await backup.exists()) {
          await backup.delete();
        }

        await file.rename(backup.path);
      }

      await temporary.rename(file.path);
    } catch (_) {
      if (!await file.exists() &&
          await backup.exists()) {
        await backup.rename(file.path);
      }

      rethrow;
    }
  }

  Future<Map<String, OperationRecoveryRecord>>
      _load() async {
    final file = await _getFile();

    final backup = File('${file.path}.bak');
    final temporary = File('${file.path}.tmp');

    if (await temporary.exists()) {
      throw const FormatException(
        'An unfinished recovery journal write '
        'was detected. Manual inspection is required.',
      );
    }

    if (!await file.exists()) {
      if (await backup.exists()) {
        throw const FormatException(
          'The primary recovery journal is missing. '
          'The backup requires manual inspection.',
        );
      }

      return {};
    }

    final content = await file.readAsString();

    final decoded = jsonDecode(content);

    if (decoded is! Map) {
      throw const FormatException(
        'Invalid recovery journal.',
      );
    }

    if (decoded['schemaVersion'] != _schemaVersion) {
      throw const FormatException(
        'Unsupported recovery journal version.',
      );
    }

    final values = decoded['records'];

    if (values is! List) {
      throw const FormatException(
        'Invalid recovery journal records.',
      );
    }

    final restored =
        <String, OperationRecoveryRecord>{};

    for (final value in values) {
      if (value is! Map) {
        throw const FormatException(
          'Invalid recovery record.',
        );
      }

      final record =
          OperationRecoveryRecord.fromJson(
        Map<String, dynamic>.from(value),
      );

      if (restored.containsKey(record.id)) {
        throw const FormatException(
          'Duplicate recovery record ID.',
        );
      }

      restored[record.id] = record;
    }

    return restored;
  }
}
