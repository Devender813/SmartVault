import 'package:flutter/services.dart';

class AndroidStorageStats {
  final String? volume;
  final int totalBytes;
  final int usedBytes;
  final int availableBytes;

  const AndroidStorageStats({
    this.volume,
    required this.totalBytes,
    required this.usedBytes,
    required this.availableBytes,
  });

  double get usagePercentage {
    if (totalBytes <= 0) return 0;

    return (usedBytes / totalBytes * 100).clamp(0, 100);
  }

  String get formattedTotal => formatBytes(totalBytes);

  String get formattedUsed => formatBytes(usedBytes);

  String get formattedAvailable => formatBytes(availableBytes);

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }

    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

class AndroidStorageStatsService {
  AndroidStorageStatsService._();

  static const MethodChannel _channel = MethodChannel('smartvault/storage');

  static Future<AndroidStorageStats> getStats() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'getStorageStats',
    );

    if (result == null) {
      throw PlatformException(
        code: 'EMPTY_STORAGE_STATS',
        message: 'The system did not return storage information.',
      );
    }

    final total = (result['totalBytes'] as num?)?.toInt();
    final available = (result['availableBytes'] as num?)?.toInt();
    final used = (result['usedBytes'] as num?)?.toInt();

    if (total == null || available == null || used == null) {
      throw PlatformException(
        code: 'INVALID_STORAGE_STATS',
        message: 'Storage information is incomplete.',
      );
    }

    return AndroidStorageStats(
      volume: result['volume'] as String?,
      totalBytes: total,
      usedBytes: used,
      availableBytes: available,
    );
  }
}
