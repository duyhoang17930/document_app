import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:xml/xml.dart';
import '../../../ooxml/engine_ooxml.dart';
import '../docx_file_store.dart';
import '../docx_validation.dart';

part 'word_draft_codec.dart';

const _part = 'word/document-app-draft.xml';
const _namespace = 'urn:document-app:draft:1';
const _savePart = 'word/document-app-save.xml';
String wordSourceHash(Uint8List bytes) => sha256.convert(bytes).toString();

enum WordDraftKind { none, available, conflict, corrupt }

class WordDraft {
  const WordDraft(this.kind, {this.bytes, this.session, this.revision = 0});
  final WordDraftKind kind;
  final Uint8List? bytes;
  final String? session;
  final int revision;
}

/// A complete DOCX and its manifest are a SINGLE validated atomic commit.
/// No independent JSON manifest can get ahead of (or lag behind) its bytes.
class WordDraftStore {
  const WordDraftStore({this.root, this.files = const DocxFileStore()});
  final Directory? root;
  final DocxFileStore files;

  Future<File> file(String documentId) async {
    final directory =
        root ??
        Directory(
          '${(await getApplicationSupportDirectory()).path}/word-drafts',
        );
    return File(
      '${directory.path}/${sha256.convert(utf8.encode(documentId))}.docx',
    );
  }

  Future<WordDraft> read(
    String documentId,
    String sourceHash, {
    Uint8List? sourceBytes,
  }) async {
    try {
      final target = await file(documentId);
      await files.recover(target.uri);
      if (!await target.exists()) return const WordDraft(WordDraftKind.none);
      return await compute(_decodeDraft, (
        await files.read(target.uri),
        documentId,
        sourceHash,
        sourceBytes,
      ));
    } catch (_) {
      return const WordDraft(WordDraftKind.corrupt);
    }
  }

  Future<void> write({
    required String documentId,
    required String sourceHash,
    required String session,
    required int revision,
    required Uint8List bytes,
    bool dirty = true,
  }) async {
    final encoded = await compute(_encodeDraft, (
      bytes,
      <String, Object>{
        'version': 1,
        'documentId': documentId,
        'sourceHash': sourceHash,
        'session': session,
        'revision': revision,
        'dirty': dirty,
      },
    ));
    final target = await file(documentId);
    await files.write(target.uri, encoded);
  }

  Future<void> discard(String documentId) async {
    final target = await file(documentId);
    for (final suffix in ['', '.tmp', '.bak']) {
      final artifact = File('${target.path}$suffix');
      if (await artifact.exists()) await artifact.delete();
    }
  }

  /// Session identity prevents revision-number reuse after reopen. Deletion
  /// runs inside the session's save pipeline, after a successful source commit.
  Future<void> discardCovered(
    String documentId,
    String session,
    int revision,
    String sourceHash,
  ) async {
    final draft = await read(documentId, sourceHash);
    if (draft.session == session && draft.revision <= revision) {
      await discard(documentId);
    }
  }
}
