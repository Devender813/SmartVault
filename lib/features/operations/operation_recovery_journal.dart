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

  final String? sourceQuarantinePath;
  final String? sourceWorkspacePath;

  final bool isDirectory;

  final bool destinationPublished;
  final bool destinationVerified;

  final bool sourceQuarantined;
  final bool sourceRemovalStarted;
  final bool sourceRemoved;

  final bool backupCleanupStarted;
  final bool backupRemoved;

  final RecoveryPhase phase;
  final RecoveryPhase? previousPhase;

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
    this.sourceQuarantinePath,
    this.sourceWorkspacePath,
    this.destinationPublished = false,
    this.destinationVerified = false,
    this.sourceQuarantined = false,
    this.sourceRemovalStarted = false,
    this.sourceRemoved = false,
    this.backupCleanupStarted = false,
    this.backupRemoved = false,
    this.previousPhase,
    this.message,
  });

  bool get isTerminal {
    return phase == RecoveryPhase.completed ||
        phase == RecoveryPhase.rolledBack;
  }

  bool get requiresAttention => !isTerminal;

  bool get isMove => type == OperationType.move;

  bool get hasVerifiedDestination =>
      destinationPublished && destinationVerified;

  bool get hasSourceQuarantine {
    final path = sourceQuarantinePath;

    return path != null && path.trim().isNotEmpty;
  }

  bool get hasBackup {
    final path = backupPath;

    return path != null && path.trim().isNotEmpty;
  }

  bool get hasPendingSourceRemoval => isMove && !sourceRemoved && !isTerminal;

  bool get hasPendingBackupCleanup =>
      hasBackup && !backupRemoved && !isTerminal;

  RecoveryPhase get lastKnownPhase {
    if (phase == RecoveryPhase.needsAttention) {
      return previousPhase ?? phase;
    }

    return phase;
  }

  // A completed record must contain sufficient
  // evidence of successful transfer finalization.
  bool get hasVerifiedCompletion {
    if (phase != RecoveryPhase.completed || !hasVerifiedDestination) {
      return false;
    }

    if (isMove && !sourceRemoved) {
      return false;
    }

    if (hasBackup && !backupRemoved) {
      return false;
    }

    return true;
  }

  OperationRecoveryRecord copyWith({
    RecoveryPhase? phase,
    String? stagingPath,
    String? backupPath,
    String? workspacePath,
    String? sourceQuarantinePath,
    String? sourceWorkspacePath,
    bool? destinationPublished,
    bool? destinationVerified,
    bool? sourceQuarantined,
    bool? sourceRemovalStarted,
    bool? sourceRemoved,
    bool? backupCleanupStarted,
    bool? backupRemoved,
    String? message,
  }) {
    final nextPhase = phase ?? this.phase;

    final lastPhase = nextPhase == this.phase
        ? previousPhase
        : this.phase == RecoveryPhase.needsAttention
            ? previousPhase ?? this.phase
            : this.phase;

    return OperationRecoveryRecord(
      id: id,
      operationId: operationId,
      type: type,
      backend: backend,
      sourcePath: sourcePath,
      destinationPath: destinationPath,
      isDirectory: isDirectory,
      phase: nextPhase,
      previousPhase: lastPhase,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
      stagingPath: stagingPath ?? this.stagingPath,
      backupPath: backupPath ?? this.backupPath,
      workspacePath: workspacePath ?? this.workspacePath,
      sourceQuarantinePath: sourceQuarantinePath ?? this.sourceQuarantinePath,
      sourceWorkspacePath: sourceWorkspacePath ?? this.sourceWorkspacePath,
      destinationPublished: destinationPublished ?? this.destinationPublished,
      destinationVerified: destinationVerified ?? this.destinationVerified,
      sourceQuarantined: sourceQuarantined ?? this.sourceQuarantined,
      sourceRemovalStarted: sourceRemovalStarted ?? this.sourceRemovalStarted,
      sourceRemoved: sourceRemoved ?? this.sourceRemoved,
      backupCleanupStarted: backupCleanupStarted ?? this.backupCleanupStarted,
      backupRemoved: backupRemoved ?? this.backupRemoved,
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
      'sourceQuarantinePath': sourceQuarantinePath,
      'sourceWorkspacePath': sourceWorkspacePath,
      'isDirectory': isDirectory,
      'destinationPublished': destinationPublished,
      'destinationVerified': destinationVerified,
      'sourceQuarantined': sourceQuarantined,
      'sourceRemovalStarted': sourceRemovalStarted,
      'sourceRemoved': sourceRemoved,
      'backupCleanupStarted': backupCleanupStarted,
      'backupRemoved': backupRemoved,
      'phase': phase.name,
      'previousPhase': previousPhase?.name,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'message': message,
    };
  }

  factory OperationRecoveryRecord.fromJson(
    Map<String, dynamic> data,
  ) {
    final previousPhaseName = data['previousPhase'] as String?;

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
      destinationPath: data['destinationPath'] as String,
      stagingPath: data['stagingPath'] as String?,
      backupPath: data['backupPath'] as String?,
      workspacePath: data['workspacePath'] as String?,
      sourceQuarantinePath: data['sourceQuarantinePath'] as String?,
      sourceWorkspacePath: data['sourceWorkspacePath'] as String?,
      isDirectory: data['isDirectory'] as bool,
      destinationPublished: data['destinationPublished'] as bool? ?? false,
      destinationVerified: data['destinationVerified'] as bool? ?? false,
      sourceQuarantined: data['sourceQuarantined'] as bool? ?? false,
      sourceRemovalStarted: data['sourceRemovalStarted'] as bool? ?? false,
      sourceRemoved: data['sourceRemoved'] as bool? ?? false,
      backupCleanupStarted: data['backupCleanupStarted'] as bool? ?? false,
      backupRemoved: data['backupRemoved'] as bool? ?? false,
      phase: RecoveryPhase.values.byName(
        data['phase'] as String,
      ),
      previousPhase: previousPhaseName == null
          ? null
          : RecoveryPhase.values.byName(
              previousPhaseName,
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
  static const int _schemaVersion = 2;

  static const Set<int> _supportedVersions = {
    1,
    2,
  };

  static final Random _random = Random.secure();

  static final OperationRecoveryJournal instance = OperationRecoveryJournal._();

  OperationRecoveryJournal._();

  final Map<String, OperationRecoveryRecord> _records = {};

  Future<void> _pending = Future<void>.value();

  bool _initialized = false;
  bool _writeBlocked = false;

  bool get isInitialized => _initialized;

  bool get isWriteBlocked => _writeBlocked;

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

  int get pendingCount => pendingRecords.length;

  bool get hasPendingRecords => pendingCount > 0;

  // Verified completion evidence is retained
  // for startup reconciliation and retry protection.
  List<OperationRecoveryRecord> get completedRecords {
    return List.unmodifiable(
      records.where(
        (record) => record.hasVerifiedCompletion,
      ),
    );
  }

  List<OperationRecoveryRecord> get rolledBackRecords {
    return List.unmodifiable(
      records.where(
        (record) => record.phase == RecoveryPhase.rolledBack,
      ),
    );
  }

  OperationRecoveryRecord? recordById(String id) {
    return _records[id];
  }

  List<OperationRecoveryRecord> recordsForOperation(
    String operationId,
  ) {
    return List.unmodifiable(
      records.where(
        (record) => record.operationId == operationId,
      ),
    );
  }

  List<OperationRecoveryRecord> pendingForOperation(
    String operationId,
  ) {
    return List.unmodifiable(
      pendingRecords.where(
        (record) => record.operationId == operationId,
      ),
    );
  }

  List<OperationRecoveryRecord> completedForOperation(
    String operationId,
  ) {
    return List.unmodifiable(
      completedRecords.where(
        (record) => record.operationId == operationId,
      ),
    );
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
    final support = await getApplicationSupportDirectory();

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
      if (_initialized) {
        _ensureInitialized();
        return;
      }

      final restored = await _load();

      _records
        ..clear()
        ..addAll(restored);

      _initialized = true;
      _writeBlocked = false;
    });
  }

  void _ensureInitialized() {
    if (!_initialized) {
      throw StateError(
        'Recovery journal has not been initialized.',
      );
    }

    if (_writeBlocked) {
      throw StateError(
        'Recovery journal writes are blocked after '
        'a persistence failure. Inspection is required.',
      );
    }
  }

  String _generateId() {
    String id;

    do {
      final timestamp = DateTime.now().microsecondsSinceEpoch;

      final randomValue = _random.nextInt(0x7FFFFFFF);

      id = '${timestamp}_$randomValue';
    } while (_records.containsKey(id));

    return id;
  }

  // --------------------------------------------------
  // Recovery transaction creation.
  // --------------------------------------------------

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
    String? sourceQuarantinePath,
    String? sourceWorkspacePath,
  }) {
    return _serialize(() async {
      _ensureInitialized();

      if (operationId.trim().isEmpty ||
          sourcePath.trim().isEmpty ||
          destinationPath.trim().isEmpty) {
        throw ArgumentError(
          'Recovery record contains empty required fields.',
        );
      }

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
        sourceQuarantinePath: sourceQuarantinePath,
        sourceWorkspacePath: sourceWorkspacePath,
      );

      _validateRecord(record);

      final updated = Map<String, OperationRecoveryRecord>.from(
        _records,
      );

      updated[record.id] = record;

      await _save(updated);

      _records[record.id] = record;

      return record;
    });
  }

  // --------------------------------------------------
  // Recovery transaction updates.
  // --------------------------------------------------

  Future<OperationRecoveryRecord> update({
    required String id,
    required RecoveryPhase phase,
    String? stagingPath,
    String? backupPath,
    String? workspacePath,
    String? sourceQuarantinePath,
    String? sourceWorkspacePath,
    bool? destinationPublished,
    bool? destinationVerified,
    bool? sourceQuarantined,
    bool? sourceRemovalStarted,
    bool? sourceRemoved,
    bool? backupCleanupStarted,
    bool? backupRemoved,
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
        sourceQuarantinePath: sourceQuarantinePath,
        sourceWorkspacePath: sourceWorkspacePath,
        destinationPublished: destinationPublished,
        destinationVerified: destinationVerified,
        sourceQuarantined: sourceQuarantined,
        sourceRemovalStarted: sourceRemovalStarted,
        sourceRemoved: sourceRemoved,
        backupCleanupStarted: backupCleanupStarted,
        backupRemoved: backupRemoved,
        message: message,
      );

      _validateRecord(record);

      final updated = Map<String, OperationRecoveryRecord>.from(
        _records,
      );

      updated[id] = record;

      await _save(updated);

      _records[id] = record;

      return record;
    });
  }

  Future<OperationRecoveryRecord> prepareSourceRemoval({
    required String id,
    required String quarantinePath,
    required String sourceWorkspacePath,
  }) {
    return update(
      id: id,
      phase: RecoveryPhase.sourceRemovalPending,
      sourceQuarantinePath: quarantinePath,
      sourceWorkspacePath: sourceWorkspacePath,
    );
  }

  Future<OperationRecoveryRecord> markSourceQuarantined(
    String id,
  ) {
    return update(
      id: id,
      phase: RecoveryPhase.sourceRemovalPending,
      sourceQuarantined: true,
    );
  }

  Future<OperationRecoveryRecord> markSourceRemovalStarted(
    String id,
  ) {
    return update(
      id: id,
      phase: RecoveryPhase.sourceRemovalPending,
      sourceRemovalStarted: true,
    );
  }

  Future<OperationRecoveryRecord> markSourceRemoved(
    String id,
  ) {
    return update(
      id: id,
      phase: RecoveryPhase.sourceRemoved,
      sourceRemoved: true,
    );
  }

  Future<OperationRecoveryRecord> markDestinationPublished(
    String id,
  ) {
    return update(
      id: id,
      phase: RecoveryPhase.published,
      destinationPublished: true,
      destinationVerified: false,
    );
  }

  Future<OperationRecoveryRecord> markDestinationVerified(
    String id,
  ) {
    return update(
      id: id,
      phase: RecoveryPhase.verified,
      destinationPublished: true,
      destinationVerified: true,
    );
  }

  Future<OperationRecoveryRecord> markBackupCleanupStarted(
    String id,
  ) {
    return update(
      id: id,
      phase: RecoveryPhase.cleanupPending,
      backupCleanupStarted: true,
    );
  }

  Future<OperationRecoveryRecord> markBackupRemoved(
    String id,
  ) {
    return update(
      id: id,
      phase: RecoveryPhase.cleanupPending,
      backupRemoved: true,
    );
  }

  Future<OperationRecoveryRecord> complete(
    String id,
  ) {
    // Completion is validated centrally before
    // the terminal record is persisted.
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

  // --------------------------------------------------
  // Recovery record safety validation.
  // --------------------------------------------------

  void _validateRecord(
    OperationRecoveryRecord record,
  ) {
    if (record.id.trim().isEmpty ||
        record.operationId.trim().isEmpty ||
        record.sourcePath.trim().isEmpty ||
        record.destinationPath.trim().isEmpty) {
      throw const FormatException(
        'Invalid recovery record fields.',
      );
    }

    if (record.destinationVerified && !record.destinationPublished) {
      throw StateError(
        'An unpublished destination cannot be verified.',
      );
    }

    if (record.sourceQuarantined &&
        (!record.isMove ||
            !record.hasSourceQuarantine ||
            record.sourceWorkspacePath == null ||
            record.sourceWorkspacePath!.trim().isEmpty)) {
      throw StateError(
        'Invalid source quarantine state.',
      );
    }

    if (record.sourceRemovalStarted &&
        (!record.isMove ||
            !record.sourceQuarantined ||
            !record.hasVerifiedDestination)) {
      throw StateError(
        'Source removal requires a quarantined source '
        'and a verified destination.',
      );
    }

    if (record.sourceRemoved && !record.sourceRemovalStarted) {
      throw StateError(
        'Source removal was not recorded before completion.',
      );
    }

    if (record.backupCleanupStarted &&
        (!record.hasBackup ||
            !record.hasVerifiedDestination ||
            (record.isMove && !record.sourceRemoved))) {
      throw StateError(
        'Backup cleanup requires a verified destination '
        'and completed move finalization.',
      );
    }

    if (record.backupRemoved && !record.backupCleanupStarted) {
      throw StateError(
        'Backup cleanup was not recorded before completion.',
      );
    }

    // A terminal completion record must never
    // claim success without verified transfer evidence.
    if (record.phase == RecoveryPhase.completed) {
      if (!record.hasVerifiedDestination) {
        throw StateError(
          'A transfer cannot be completed without '
          'a verified destination.',
        );
      }

      if (record.isMove && !record.sourceRemoved) {
        throw StateError(
          'A move cannot be completed before '
          'source removal is finalized.',
        );
      }

      if (record.hasBackup && !record.backupRemoved) {
        throw StateError(
          'A transfer cannot be completed while '
          'backup finalization is pending.',
        );
      }
    }

    if (record.phase == RecoveryPhase.rolledBack &&
        (record.sourceRemovalStarted || record.backupCleanupStarted)) {
      throw StateError(
        'An operation with destructive finalization '
        'cannot be marked as rolled back automatically.',
      );
    }
  }

  // --------------------------------------------------
  // Recovery evidence retention.
  // --------------------------------------------------

  Future<void> removeCompletedRecords() {
    return _serialize(() async {
      _ensureInitialized();

      // Intentionally retain all terminal records.
      //
      // A completed journal record may contain the
      // only durable evidence of a successful transfer
      // after an unexpected application shutdown.
      //
      // Removing that evidence prematurely could
      // permit duplicate retries or unsafe cleanup.
      //
      // Rolled-back records are also retained until
      // durable reconciliation and retention policies
      // have been implemented.
      //
      // No recovery evidence is removed here.
    });
  }

  // --------------------------------------------------
  // Persistent recovery journal storage.
  // --------------------------------------------------

  Future<void> _save(
    Map<String, OperationRecoveryRecord> records,
  ) async {
    try {
      await _writeJournal(records);
    } catch (_) {
      // Do not allow another write to overwrite
      // evidence of an unsuccessful journal update.
      _writeBlocked = true;
      rethrow;
    }
  }

  Future<void> _writeJournal(
    Map<String, OperationRecoveryRecord> records,
  ) async {
    final file = await _getFile();

    final temporary = File('${file.path}.tmp');
    final backup = File('${file.path}.bak');

    if (await temporary.exists()) {
      throw const FileSystemException(
        'An unfinished journal write already exists.',
      );
    }

    final data = jsonEncode({
      'schemaVersion': _schemaVersion,
      'savedAt': DateTime.now().toIso8601String(),
      'records': records.values.map((record) => record.toJson()).toList(),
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
      if (!await file.exists() && await backup.exists()) {
        await backup.rename(file.path);
      }

      rethrow;
    }
  }

  Future<Map<String, OperationRecoveryRecord>> _load() async {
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

    final version = decoded['schemaVersion'];

    if (version is! int || !_supportedVersions.contains(version)) {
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

    final restored = <String, OperationRecoveryRecord>{};

    for (final value in values) {
      if (value is! Map) {
        throw const FormatException(
          'Invalid recovery record.',
        );
      }

      final record = OperationRecoveryRecord.fromJson(
        Map<String, dynamic>.from(value),
      );

      _validateRecord(record);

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
