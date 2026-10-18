import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:google_sign_in/google_sign_in.dart';

enum CloudProvider { googleDrive, dropbox }

class CloudFile {
  const CloudFile(
    this.id,
    this.name, {
    this.folder = false,
    this.mimeType = '',
  });
  final String id, name, mimeType;
  final bool folder;
}

class CloudFilePage {
  const CloudFilePage(this.files, this.cursor);
  final List<CloudFile> files;
  final String? cursor;
}

class CloudReply {
  const CloudReply(this.status, this.bytes);
  final int status;
  final Uint8List bytes;
  Map<String, dynamic> get json =>
      jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
}

typedef CloudTransport =
    Future<CloudReply> Function(
      String method,
      Uri uri,
      Map<String, String> headers,
      Uint8List? body,
    );

/// Explicit OAuth connections; no file is transferred until a user chooses it.
class CloudDocuments {
  CloudDocuments(
    this.provider, {
    CloudTransport? transport,
    this.accessTokenProvider,
  }) : _transport = transport ?? _request;
  final CloudProvider provider;
  final CloudTransport _transport;
  final Future<String> Function()? accessTokenProvider;
  static const googleWebClient = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const googleIosClient = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');
  static const dropboxKey = String.fromEnvironment('DROPBOX_APP_KEY');
  static const callback = 'documentapp-oauth://callback';
  static const _storage = FlutterSecureStorage();
  GoogleSignIn? _google;
  String? _token;
  DateTime? _expires;
  bool get configured =>
      accessTokenProvider != null ||
      (provider == CloudProvider.googleDrive
          ? googleWebClient.isNotEmpty &&
                (!Platform.isIOS || googleIosClient.isNotEmpty)
          : dropboxKey.isNotEmpty);

  Future<void> connect() async {
    if (!configured) {
      throw StateError(
        'This cloud connection is not configured in this build. You can import through Device files.',
      );
    }
    if (accessTokenProvider != null) {
      _token = await accessTokenProvider!();
      return;
    }
    if (provider == CloudProvider.googleDrive) {
      _google ??= GoogleSignIn(
        clientId: Platform.isIOS ? googleIosClient : null,
        serverClientId: googleWebClient,
        scopes: [
          'https://www.googleapis.com/auth/drive.readonly',
          'https://www.googleapis.com/auth/drive.file',
        ],
      );
      final account =
          await _google!.signInSilently() ?? await _google!.signIn();
      if (account == null) throw const CloudCancelled();
      _token = (await account.authentication).accessToken;
      if (_token == null) {
        throw StateError('Google Drive authorization was not granted.');
      }
      _expires = DateTime.now().add(const Duration(minutes: 45));
      return;
    }
    final refresh = await _storage.read(key: 'dropbox_refresh');
    if (refresh != null) {
      try {
        await _dropboxToken({
          'grant_type': 'refresh_token',
          'refresh_token': refresh,
        });
        return;
      } on _CloudAuthorizationExpired {
        await _storage.delete(key: 'dropbox_refresh');
      }
    }
    String random() => base64UrlEncode(
      List<int>.generate(32, (_) => Random.secure().nextInt(256)),
    ).replaceAll('=', '');
    final verifier = random(), state = random();
    final challenge = base64UrlEncode(
      sha256.convert(utf8.encode(verifier)).bytes,
    ).replaceAll('=', '');
    final url = Uri.https('www.dropbox.com', '/oauth2/authorize', {
      'client_id': dropboxKey,
      'response_type': 'code',
      'redirect_uri': callback,
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'state': state,
      'token_access_type': 'offline',
    });
    final response = Uri.parse(
      await FlutterWebAuth2.authenticate(
        url: url.toString(),
        callbackUrlScheme: 'documentapp-oauth',
      ),
    );
    if (response.scheme != 'documentapp-oauth' ||
        response.host != 'callback' ||
        response.queryParameters['state'] != state) {
      throw StateError('Cloud authorization could not be verified.');
    }
    final code = response.queryParameters['code'];
    if (code == null) throw const CloudCancelled();
    await _dropboxToken({
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': callback,
      'code_verifier': verifier,
    });
  }

  Future<void> _dropboxToken(Map<String, String> values) async {
    final form = Uri(
      queryParameters: {...values, 'client_id': dropboxKey},
    ).query;
    final response = await _transport(
      'POST',
      Uri.https('api.dropboxapi.com', '/oauth2/token'),
      {'Content-Type': 'application/x-www-form-urlencoded'},
      Uint8List.fromList(utf8.encode(form)),
    );
    if (response.status == 400 || response.status == 401) {
      throw const _CloudAuthorizationExpired();
    }
    if (response.status != 200) {
      throw StateError('Dropbox is unavailable. Try again later.');
    }
    final data = response.json;
    _token = data['access_token'] as String;
    _expires = DateTime.now().add(
      Duration(seconds: (data['expires_in'] as num?)?.toInt() ?? 3600),
    );
    if (data['refresh_token'] case final String token) {
      await _storage.write(key: 'dropbox_refresh', value: token);
    }
  }

  Future<void> disconnect() async {
    if (_token != null && provider == CloudProvider.dropbox) {
      try {
        await _api('POST', 'api.dropboxapi.com', '/2/auth/token/revoke');
      } catch (_) {
        /* Local disconnect is always available. */
      }
    }
    if (_google != null) await _google!.disconnect();
    if (provider == CloudProvider.dropbox) {
      await _storage.delete(key: 'dropbox_refresh');
    }
    _token = null;
    _expires = null;
  }

  Future<CloudReply> _api(
    String method,
    String host,
    String path, {
    Map<String, String>? query,
    Map<String, String> headers = const {},
    Uint8List? body,
  }) async {
    if (_token == null ||
        (_expires?.isBefore(DateTime.now().add(const Duration(minutes: 1))) ??
            false)) {
      await connect();
    }
    final response = await _transport(method, Uri.https(host, path, query), {
      'Authorization': 'Bearer $_token',
      ...headers,
    }, body);
    if (response.status == 401) {
      _token = null;
      throw StateError('Cloud session expired. Connect again.');
    }
    if (response.status < 200 || response.status >= 300) {
      throw StateError(
        'Cloud request failed (${response.status}). Check access and try again.',
      );
    }
    return response;
  }

  Future<CloudFilePage> list({String folder = '', String? cursor}) async {
    if (provider == CloudProvider.googleDrive) {
      final parent = (folder.isEmpty ? 'root' : folder).replaceAll("'", "\\'");
      final response = await _api(
        'GET',
        'www.googleapis.com',
        '/drive/v3/files',
        query: {
          'q': "'$parent' in parents and trashed = false",
          'fields': 'nextPageToken,files(id,name,mimeType)',
          'pageSize': '100',
          'orderBy': 'folder,name',
          if (cursor != null) 'pageToken': cursor,
        },
      );
      final data = response.json;
      return CloudFilePage([
        for (final file in data['files'] as List)
          CloudFile(
            file['id'],
            file['name'],
            folder: file['mimeType'] == 'application/vnd.google-apps.folder',
            mimeType: file['mimeType'],
          ),
      ], data['nextPageToken'] as String?);
    }
    final response = await _api(
      'POST',
      'api.dropboxapi.com',
      cursor == null ? '/2/files/list_folder' : '/2/files/list_folder/continue',
      headers: {'Content-Type': 'application/json'},
      body: Uint8List.fromList(
        utf8.encode(
          jsonEncode(
            cursor == null
                ? {'path': folder, 'limit': 100}
                : {'cursor': cursor},
          ),
        ),
      ),
    );
    final data = response.json;
    return CloudFilePage([
      for (final file in data['entries'] as List)
        CloudFile(
          file['path_lower'] ?? file['id'],
          file['name'],
          folder: file['.tag'] == 'folder',
        ),
    ], data['has_more'] == true ? data['cursor'] as String : null);
  }

  Future<(String, Uint8List)> download(CloudFile file) async {
    if (provider == CloudProvider.dropbox) {
      final response = await _api(
        'POST',
        'content.dropboxapi.com',
        '/2/files/download',
        headers: {
          'Dropbox-API-Arg': _asciiJson({'path': file.id}),
        },
      );
      return (file.name, response.bytes);
    }
    final export = switch (file.mimeType) {
      'application/vnd.google-apps.spreadsheet' => (
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        '.xlsx',
      ),
      'application/vnd.google-apps.presentation' => (
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        '.pptx',
      ),
      _ => null,
    };
    if (export == null &&
        file.mimeType.startsWith('application/vnd.google-apps.')) {
      throw StateError(
        'Export this Google document from Drive before importing it.',
      );
    }
    final response = await _api(
      'GET',
      'www.googleapis.com',
      '/drive/v3/files/${Uri.encodeComponent(file.id)}${export == null ? '' : '/export'}',
      query: export == null ? {'alt': 'media'} : {'mimeType': export.$1},
    );
    return ('${file.name}${export?.$2 ?? ''}', response.bytes);
  }

  Future<void> upload(
    String name,
    Uint8List bytes, {
    String folder = '',
  }) async {
    if (bytes.length > 50 * 1024 * 1024) {
      throw StateError('Choose a file smaller than 50 MB.');
    }
    if (provider == CloudProvider.dropbox) {
      await _api(
        'POST',
        'content.dropboxapi.com',
        '/2/files/upload',
        headers: {
          'Content-Type': 'application/octet-stream',
          'Dropbox-API-Arg': _asciiJson({
            'path': '$folder/$name',
            'mode': 'add',
            'autorename': true,
          }),
        },
        body: bytes,
      );
      return;
    }
    final boundary = 'documentapp_${DateTime.now().microsecondsSinceEpoch}';
    final body = BytesBuilder()
      ..add(
        utf8.encode(
          '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n${jsonEncode({
            'name': name,
            'parents': [folder.isEmpty ? 'root' : folder],
          })}\r\n--$boundary\r\nContent-Type: application/octet-stream\r\n\r\n',
        ),
      )
      ..add(bytes)
      ..add(utf8.encode('\r\n--$boundary--\r\n'));
    await _api(
      'POST',
      'www.googleapis.com',
      '/upload/drive/v3/files',
      query: {'uploadType': 'multipart'},
      headers: {'Content-Type': 'multipart/related; boundary=$boundary'},
      body: body.takeBytes(),
    );
  }

  static Future<CloudReply> _request(
    String method,
    Uri uri,
    Map<String, String> headers,
    Uint8List? body,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    try {
      final request = await client.openUrl(method, uri);
      request.followRedirects = false;
      headers.forEach((k, v) => request.headers.set(k, v));
      if (body != null) request.add(body);
      final response = await request.close().timeout(
        const Duration(seconds: 60),
      );
      final bytes = BytesBuilder();
      await for (final chunk in response.timeout(const Duration(seconds: 60))) {
        if (bytes.length + chunk.length > 50 * 1024 * 1024) {
          throw StateError('Cloud file exceeds 50 MB.');
        }
        bytes.add(chunk);
      }
      return CloudReply(response.statusCode, bytes.takeBytes());
    } finally {
      client.close(force: true);
    }
  }
}

class CloudCancelled implements Exception {
  const CloudCancelled();
}

class _CloudAuthorizationExpired implements Exception {
  const _CloudAuthorizationExpired();
}

String _asciiJson(Object value) => String.fromCharCodes(
  jsonEncode(value).codeUnits.expand(
    (unit) => unit > 127
        ? ('\\u${unit.toRadixString(16).padLeft(4, '0')}').codeUnits
        : [unit],
  ),
);
