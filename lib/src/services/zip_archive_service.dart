import 'package:archive/archive.dart';
import 'dart:io' as io;
import 'package:document_app/core/document_app_core.dart';

class ZipArchiveService {
  static const maxEntrySize = 64 * 1024 * 1024;
  static const maxTotalSize = 256 * 1024 * 1024;

  List<ArchiveFile> read(List<int> bytes) {
    if (bytes.length < 22 || bytes[0] != 80 || bytes[1] != 75) {
      throw const FormatException('Invalid ZIP archive');
    }
    final directory = ZipDirectory()..read(InputMemoryStream(bytes));
    if (directory.filePosition < 0) {
      throw const FormatException('Incomplete ZIP archive');
    }
    final entries = <ArchiveFile>[];
    var total = 0;
    if (directory.fileHeaders.length > 10000) {
      throw const FormatException('Archive too large');
    }
    for (final header in directory.fileHeaders) {
      final name = header.filename;
      final mode = header.externalFileAttributes >> 16;
      if ((mode & 0xf000) == 0xa000 ||
          name.endsWith('/') ||
          name.endsWith('\\')) {
        continue;
      }
      if ((header.generalPurposeBitFlag & 1) != 0 ||
          ![0, 8, 12].contains(header.compressionMethod)) {
        throw const FormatException(
          'Unsupported encrypted or compressed archive',
        );
      }
      total += header.uncompressedSize;
      if (header.uncompressedSize > maxEntrySize || total > maxTotalSize) {
        throw const FormatException('Archive too large');
      }
      entries.add(
        ArchiveFile.file(name, header.uncompressedSize, header.file!)
          ..crc32 = header.crc32,
      );
    }
    return entries;
  }

  Future<FileItem> extract(ArchiveFile entry, SandboxFileService files) async {
    if (!entry.isFile || entry.isSymbolicLink || entry.size > maxEntrySize) {
      throw const FormatException('Unsupported archive entry');
    }
    // Never use archive paths as filesystem paths. Import just the filename,
    // using the sandbox's sanitization and collision-safe naming.
    final name = entry.name.replaceAll('\\', '/').split('/').last;
    if (name.isEmpty || name == '.' || name == '..') {
      throw const FormatException('Invalid filename');
    }
    final output = _BoundedOutput(entry.size);
    final raw = entry.rawContent;
    if (raw is ZipFile && raw.compressionMethod == CompressionType.deflate) {
      final input = raw.getStream(decompress: false);
      final position = input.position;
      try {
        final decoder = io.ZLibDecoder(
          raw: true,
        ).startChunkedConversion(_OutputSink(output));
        while (!input.isEOS) {
          decoder.add(
            input.readBytes(input.length.clamp(0, 1024)).toUint8List(),
          );
        }
        decoder.close();
      } finally {
        input.setPosition(position);
      }
    } else {
      entry.decompress(output);
    }
    final bytes = output.getBytes();
    if (bytes.length != entry.size || getCrc32(bytes) != entry.crc32) {
      throw const FormatException('Corrupt ZIP entry');
    }
    return files.importBytes(bytes: bytes, name: name);
  }
}

class _OutputSink implements Sink<List<int>> {
  _OutputSink(this.output);
  final OutputStream output;
  @override
  void add(List<int> data) => output.writeBytes(data);
  @override
  void close() {}
}

class _BoundedOutput extends OutputMemoryStream {
  _BoundedOutput(this.limit);
  final int limit;
  void _check(int count) {
    if (length + count > limit) {
      throw const FormatException('ZIP entry exceeds its declared size');
    }
  }

  @override
  void writeByte(int value) {
    _check(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _check(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    _check(stream.length);
    super.writeStream(stream);
  }
}
