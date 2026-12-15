import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';

import '../operations/operation_path_utils.dart';

typedef ZipPath = OperationPathUtils;

class ZipLimits {
  final int bytes, count, depth;
  const ZipLimits({
    this.bytes = 2 * 1024 * 1024 * 1024,
    this.count = 10000,
    this.depth = 32,
  });
  String validate(String raw) {
    if (raw.contains('\\') || raw.startsWith('/') || raw.length > 1024)
      throw const FormatException('Unsafe ZIP path');
    final name = raw.endsWith('/') ? raw.substring(0, raw.length - 1) : raw;
    final parts = name.split('/');
    if (parts.length > depth)
      throw const FormatException('ZIP folder depth exceeded');
    for (final part in parts) {
      ZipPath.validateName(part);
      if (part.length > 240 || part.toLowerCase().startsWith('.sv-'))
        throw const FormatException('Reserved or oversized entry');
    }
    return name;
  }
}

class ZipMember {
  final String name;
  final bool directory, encrypted;
  final int packed, size;
  const ZipMember(
    this.name,
    this.directory,
    this.encrypted,
    this.packed,
    this.size,
  );
  bool included(Set<String> selection) =>
      selection.isEmpty ||
      selection.contains(name) ||
      selection.any((s) => name.startsWith('$s/'));
}

class ZipPlan {
  final List<String> sources;
  final bool create;
  final String? output, password;
  final int level;
  final Set<String> selection;
  final ZipLimits limits;
  const ZipPlan(
    this.sources, {
    this.create = false,
    this.output,
    this.password,
    this.level = 6,
    this.selection = const {},
    this.limits = const ZipLimits(),
  });
}

class ZipService {
  static Future<List<ZipMember>> inspect(
    String path, {
    ZipLimits limits = const ZipLimits(),
  }) => Isolate.run(() => read(path, limits));
  static List<ZipMember> read(
    String path,
    ZipLimits limits, {
    String? password,
    void Function(ZipMember, ZipFile)? visit,
  }) {
    final input = InputFileStream(path);
    try {
      final directory = ZipDirectory();
      final names = <String>{};
      final result = <ZipMember>[];
      int total = 0;
      for (final h in directory.headers(
        input,
        verify: true,
        password: password,
      )) {
        if (directory.centralDirectorySize > 16 * 1024 * 1024 ||
            directory.totalCentralDirectoryEntries > limits.count ||
            result.length >= limits.count)
          throw const FormatException('ZIP directory limit exceeded');
        final name = limits.validate(h.filename);
        if (!names.add(name.toLowerCase()))
          throw const FormatException('Duplicate ZIP path');
        final mode = (h.externalFileAttributes >> 16) & 0xf000;
        if (![0, 0x4000, 0x8000].contains(mode) ||
            (h.externalFileAttributes & 0x400) != 0)
          throw const FormatException(
            'Links and special files are unsupported',
          );
        final folder =
            h.filename.endsWith('/') ||
            mode == 0x4000 ||
            (h.externalFileAttributes & 16) != 0;
        total += h.uncompressedSize;
        if (h.uncompressedSize < 0 ||
            h.compressedSize < 0 ||
            total > limits.bytes ||
            h.compressedSize > limits.bytes ||
            (folder && h.uncompressedSize != 0))
          throw const FormatException('ZIP size limit exceeded');
        if (![0, 8, 99].contains(h.compressionMethod) ||
            (h.generalPurposeBitFlag & 0x40) != 0)
          throw const FormatException(
            'Unsupported ZIP compression or encryption',
          );
        final file = h.file!;
        if (file.unsupportedMethod != null ||
            file.uncompressedSize != h.uncompressedSize ||
            file.compressedSize != h.compressedSize ||
            ![
              CompressionType.none,
              CompressionType.deflate,
            ].contains(file.compressionMethod))
          throw const FormatException('Inconsistent or unsupported ZIP header');
        file.verify = true;
        file.throwOnError = true;
        final member = ZipMember(
          name,
          folder,
          (h.generalPurposeBitFlag & 1) != 0,
          h.compressedSize,
          h.uncompressedSize,
        );
        result.add(member);
        visit?.call(member, file);
      }
      if (directory.filePosition < 0 ||
          directory.numberOfThisDisk != 0 ||
          directory.totalCentralDirectoryEntries != result.length)
        throw const FormatException('Invalid or split ZIP');
      return result;
    } finally {
      input.closeSync();
    }
  }

  static String checkedPath(
    Directory root,
    String relative, {
    required bool folder,
  }) {
    final parts = relative.split('/');
    var parent = root;
    for (final segment in parts.take(parts.length - 1)) {
      final dir = Directory(ZipPath.join(parent.path, segment));
      if (FileSystemEntity.typeSync(dir.path, followLinks: false) ==
          FileSystemEntityType.notFound)
        dir.createSync();
      ensureLocal(dir, root);
      parent = dir;
    }
    ensureLocal(parent, root);
    final path = ZipPath.join(parent.path, parts.last);
    if (folder) {
      final dir = Directory(path);
      if (!dir.existsSync()) dir.createSync();
      ensureLocal(dir, root);
    } else {
      File(path).createSync(exclusive: true);
    }
    return path;
  }

  static void ensureLocal(Directory dir, Directory root) {
    if (FileSystemEntity.typeSync(dir.path, followLinks: false) !=
            FileSystemEntityType.directory ||
        !ZipPath.samePath(dir.resolveSymbolicLinksSync(), dir.path) ||
        (!ZipPath.samePath(dir.path, root.path) &&
            !ZipPath.isInside(dir.path, root.path)))
      throw const FileSystemException('Unsafe staging directory');
  }

  static void extract(
    ZipPlan plan,
    Directory root, {
    int? previewLimit,
    void Function(String)? onCreated,
    void Function(int, int, String)? progress,
    void Function()? check,
  }) {
    var written = 0, processed = 0;
    final wanted = plan.selection;
    final matched = <String>{};
    read(
      plan.sources.single,
      plan.limits,
      password: plan.password,
      visit: (m, file) {
        check?.call();
        if (!m.included(wanted)) return;
        if (previewLimit != null &&
            (m.directory ||
                !wanted.contains(m.name) ||
                m.size > previewLimit ||
                processed > 0))
          throw const FormatException('Preview entry changed or too large');
        for (final name in wanted) {
          if (name == m.name || m.name.startsWith('$name/')) matched.add(name);
        }
        final path = checkedPath(root, m.name, folder: m.directory);
        if (!m.directory) {
          onCreated?.call(path);
          final stream = OutputFileStream(path);
          try {
            file.decompress(stream);
            if (stream.length != m.size ||
                written + stream.length > plan.limits.bytes)
              throw const FormatException('Invalid extracted size');
            written += stream.length;
          } finally {
            stream.closeSync();
          }
        }
        // Previews and other callers can extract without a progress listener.
        processed++;
        progress?.call(written, processed, m.name);
      },
    );
    if (matched.length != wanted.length || processed == 0)
      throw const FormatException('Selected ZIP entries unavailable');
  }

  static void create(
    ZipPlan plan,
    Directory stage, {
    void Function(int, int, String)? progress,
    void Function()? check,
  }) {
    final name = plan.limits.validate(plan.output!);
    ZipPath.validateName(name);
    final output = checkedPath(stage, name, folder: false);
    final encoder = ZipFileEncoder(password: plan.password)
      ..create(output, level: plan.level);
    var count = 0, size = 0, finished = 0;
    final names = <String>{};
    void add(String path, String relative) {
      check?.call();
      plan.limits.validate(relative);
      if (++count > plan.limits.count || !names.add(relative.toLowerCase()))
        throw const FormatException('Too many entries or duplicate paths');
      final type = FileSystemEntity.typeSync(path, followLinks: false);
      if (type == FileSystemEntityType.directory) {
        final dir = Directory(path);
        if (!ZipPath.samePath(dir.resolveSymbolicLinksSync(), path) ||
            ZipPath.pathsOverlap(path, stage.path))
          throw const FileSystemException('Unsafe source folder');
        encoder.addArchiveFile(ArchiveFile.directory('$relative/'));
        for (final child in dir.listSync(followLinks: false)) {
          add(child.path, '$relative/${ZipPath.basename(child.path)}');
        }
      } else if (type == FileSystemEntityType.file) {
        final file = File(path);
        if (!ZipPath.samePath(file.resolveSymbolicLinksSync(), path))
          throw const FileSystemException('Redirected source');
        size += file.lengthSync();
        if (size > plan.limits.bytes)
          throw const FormatException('ZIP source limit exceeded');
        encoder.addFileSync(file, relative, plan.level);
      } else {
        throw const FileSystemException(
          'Links and special files cannot be compressed',
        );
      }
      finished++;
      progress?.call(size, finished, relative);
    }

    try {
      for (final source in plan.sources) {
        add(source, ZipPath.basename(source));
      }
    } finally {
      encoder.closeSync();
    }
    final checked = read(
      output,
      plan.limits,
      password: plan.password,
      visit: (member, file) {
        check?.call();
        if (!member.directory && !file.verifyCrc32())
          throw const FormatException('ZIP verification failed');
      },
    );
    if (checked.length != count ||
        checked.fold<int>(0, (n, e) => n + e.size) != size)
      throw const FormatException('ZIP source changed during compression');
  }
}
