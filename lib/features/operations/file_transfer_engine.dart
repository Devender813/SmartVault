import 'dart:io';
import 'dart:math' as math;

import 'operation_controller.dart';

typedef FileTransferProgressCallback = void Function(
  int transferredBytes,
);

class FileTransferEngine {
  FileTransferEngine._();

  static const int chunkSize = 1024 * 1024;

  static final math.Random _random = math.Random.secure();

  static Future<int> copyFile({
    required File source,
    required File destination,
    required OperationController controller,
    required FileTransferProgressCallback onProgress,
  }) async {
    await controller.checkpoint();

    final sourceType = await FileSystemEntity.type(
      source.path,
      followLinks: false,
    );

    if (sourceType != FileSystemEntityType.file) {
      throw FileSystemException(
        'Source is not a regular file.',
        source.path,
      );
    }

    final destinationType = await FileSystemEntity.type(
      destination.path,
      followLinks: false,
    );

    if (destinationType != FileSystemEntityType.notFound) {
      throw FileSystemException(
        'Destination already exists.',
        destination.path,
      );
    }

    if (!await destination.parent.exists()) {
      throw FileSystemException(
        'Destination folder does not exist.',
        destination.parent.path,
      );
    }

    final initialStat = await source.stat();
    final expectedBytes = initialStat.size;

    final temporaryDirectory = await _createTemporaryDirectory(
      destination.parent,
    );

    final temporaryFile = File(
      '${temporaryDirectory.path}'
      '${Platform.pathSeparator}transfer.part',
    );

    RandomAccessFile? input;
    RandomAccessFile? output;

    int transferredBytes = 0;

    try {
      await controller.checkpoint();

      input = await source.open(
        mode: FileMode.read,
      );

      output = await temporaryFile.open(
        mode: FileMode.write,
      );

      while (true) {
        await controller.checkpoint();

        final bytes = await input.read(chunkSize);

        if (bytes.isEmpty) break;

        await controller.checkpoint();

        await output.writeFrom(bytes);

        transferredBytes += bytes.length;

        onProgress(transferredBytes);
      }

      await controller.checkpoint();

      await output.flush();

      await output.close();
      output = null;

      await input.close();
      input = null;

      if (transferredBytes != expectedBytes) {
        throw FileSystemException(
          'Source file size changed during transfer.',
          source.path,
        );
      }

      final finalStat = await source.stat();

      if (finalStat.type != FileSystemEntityType.file ||
          finalStat.size != initialStat.size ||
          finalStat.modified != initialStat.modified) {
        throw FileSystemException(
          'Source file changed during transfer.',
          source.path,
        );
      }

      final copiedBytes = await temporaryFile.length();

      if (copiedBytes != expectedBytes) {
        throw FileSystemException(
          'Copied file size does not match the source.',
          temporaryFile.path,
        );
      }

      await controller.checkpoint();

      final finalDestinationType = await FileSystemEntity.type(
        destination.path,
        followLinks: false,
      );

      if (finalDestinationType != FileSystemEntityType.notFound) {
        throw FileSystemException(
          'Destination appeared during transfer.',
          destination.path,
        );
      }

      await temporaryFile.rename(destination.path);

      return transferredBytes;
    } finally {
      if (input != null) {
        try {
          await input.close();
        } catch (_) {
          // Continue cleanup.
        }
      }

      if (output != null) {
        try {
          await output.close();
        } catch (_) {
          // Continue cleanup.
        }
      }

      await _cleanupTemporaryDirectory(
        temporaryDirectory,
      );
    }
  }

  static Future<int> calculateSize(
    FileSystemEntity entity, {
    required OperationController controller,
  }) async {
    await controller.checkpoint();

    final type = await FileSystemEntity.type(
      entity.path,
      followLinks: false,
    );

    if (type == FileSystemEntityType.file) {
      return File(entity.path).length();
    }

    if (type != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Unsupported filesystem entity.',
        entity.path,
      );
    }

    int totalBytes = 0;

    await for (final child in Directory(entity.path).list(
      recursive: true,
      followLinks: false,
    )) {
      await controller.checkpoint();

      final childType = await FileSystemEntity.type(
        child.path,
        followLinks: false,
      );

      if (childType == FileSystemEntityType.file) {
        totalBytes += await File(child.path).length();
      } else if (childType != FileSystemEntityType.directory) {
        throw FileSystemException(
          'Unsupported item inside source folder.',
          child.path,
        );
      }
    }

    return totalBytes;
  }

  static Future<Directory> _createTemporaryDirectory(
    Directory parent,
  ) async {
    final prefix = '.smartvault_${_random.nextInt(0x7FFFFFFF)}_';

    return parent.createTemp(prefix);
  }

  static Future<void> _cleanupTemporaryDirectory(
    Directory directory,
  ) async {
    try {
      final type = await FileSystemEntity.type(
        directory.path,
        followLinks: false,
      );

      if (type != FileSystemEntityType.directory) {
        return;
      }

      final temporaryFile = File(
        '${directory.path}'
        '${Platform.pathSeparator}transfer.part',
      );

      final fileType = await FileSystemEntity.type(
        temporaryFile.path,
        followLinks: false,
      );

      if (fileType == FileSystemEntityType.file) {
        await temporaryFile.delete();
      }

      await directory.delete();
    } catch (_) {
      // Do not recursively delete unexpected contents.
      // Interrupted-transfer recovery will handle
      // remaining temporary files separately.
    }
  }
}

class TransferSpeedMeter {
  final Stopwatch _stopwatch = Stopwatch();

  int _lastBytes = 0;
  int _lastMicroseconds = 0;

  double _bytesPerSecond = 0;

  double get bytesPerSecond => _bytesPerSecond;

  Duration get elapsed => _stopwatch.elapsed;

  void start() {
    _stopwatch.start();
  }

  void pause() {
    _stopwatch.stop();
    _bytesPerSecond = 0;
  }

  void resume(int currentBytes) {
    _lastBytes = currentBytes;
    _lastMicroseconds = _stopwatch.elapsedMicroseconds;

    _bytesPerSecond = 0;

    _stopwatch.start();
  }

  double update(int transferredBytes) {
    if (!_stopwatch.isRunning) {
      return 0;
    }

    final now = _stopwatch.elapsedMicroseconds;

    final elapsedMicroseconds = now - _lastMicroseconds;

    if (elapsedMicroseconds < 250000) {
      return _bytesPerSecond;
    }

    final byteDifference = transferredBytes - _lastBytes;

    if (byteDifference < 0) {
      _lastBytes = transferredBytes;
      _lastMicroseconds = now;
      _bytesPerSecond = 0;

      return 0;
    }

    final seconds = elapsedMicroseconds / 1000000;

    final instantSpeed = byteDifference / seconds;

    _bytesPerSecond = _bytesPerSecond == 0
        ? instantSpeed
        : (_bytesPerSecond * 0.7) + (instantSpeed * 0.3);

    _lastBytes = transferredBytes;
    _lastMicroseconds = now;

    return _bytesPerSecond;
  }

  void stop() {
    _stopwatch.stop();
    _bytesPerSecond = 0;
  }

  void reset() {
    _stopwatch
      ..stop()
      ..reset();

    _lastBytes = 0;
    _lastMicroseconds = 0;
    _bytesPerSecond = 0;
  }
}
