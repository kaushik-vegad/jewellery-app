// Talks to the online database (Supabase) and keeps a copy on the phone.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'data.dart';

/// Set when the APK is built. Empty means the trial version.
const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const String supabaseKey = String.fromEnvironment('SUPABASE_KEY');

class RemoteProblem implements Exception {
  const RemoteProblem(this.message, {this.offline = false, this.signedOut = false});
  final String message;
  final bool offline;
  final bool signedOut;
}

/// Another phone changed one of the records first.
class SaveConflict implements Exception {
  const SaveConflict();
}

class RemoteRecord {
  RemoteRecord(this.key, this.version, this.updatedAt, this.data);
  final String key; // kind/id
  final int version;
  final String updatedAt;
  final Json data;
}

class Remote {
  Remote(String url, this.apiKey)
    : url = url.trim().replaceAll(RegExp(r'/+$'), '');

  final String url;
  final String apiKey;
  String refreshToken = '';
  String _access = '';
  DateTime _expires = DateTime(2000);
  Future<void>? _refreshing;

  /// Called with each new refresh token, so the phone stays signed in.
  Future<void> Function(String refreshToken)? onNewSession;

  static const int _page = 200;

  void restore(String refresh) => refreshToken = refresh;

  void forget() {
    refreshToken = '';
    _access = '';
    onNewSession = null;
  }

  Future<(int, String)> _http(
    String method,
    String path,
    Object? body,
    String bearer,
  ) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      return await () async {
        final HttpClientRequest req = await client.openUrl(
          method,
          Uri.parse('$url$path'),
        );
        req.headers
          ..set('apikey', apiKey)
          ..set(HttpHeaders.acceptHeader, 'application/json');
        if (bearer.isNotEmpty) {
          req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearer');
        }
        if (body != null) {
          final List<int> bytes = utf8.encode(jsonEncode(body));
          req.headers.contentType = ContentType.json;
          req.contentLength = bytes.length;
          req.add(bytes);
        }
        final HttpClientResponse res = await req.close();
        return (res.statusCode, await utf8.decodeStream(res));
      }().timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw const RemoteProblem(
        'The internet is too slow right now.',
        offline: true,
      );
    } on IOException {
      throw const RemoteProblem(
        'No internet. Connect to the internet to save.',
        offline: true,
      );
    } finally {
      client.close(force: true);
    }
  }

  void _useSession(Json s) {
    _access = s['access_token'] as String;
    refreshToken = s['refresh_token'] as String;
    final int seconds = (s['expires_in'] as num?)?.toInt() ?? 3600;
    _expires = DateTime.now().add(Duration(seconds: seconds - 60));
  }

  Future<void> _refresh() => _refreshing ??= () async {
    try {
      final (int status, String text) = await _http(
        'POST',
        '/auth/v1/token?grant_type=refresh_token',
        {'refresh_token': refreshToken},
        '',
      );
      if (status >= 500 || status == 429) {
        throw RemoteProblem('The server is busy ($status).', offline: true);
      }
      if (status != 200) {
        throw const RemoteProblem('Please sign in again.', signedOut: true);
      }
      _useSession(jsonDecode(text) as Json);
      await onNewSession?.call(refreshToken);
    } finally {
      _refreshing = null;
    }
  }();

  Future<dynamic> _call(String method, String path, {Object? body}) async {
    if (DateTime.now().isAfter(_expires)) await _refresh();
    (int, String) r = await _http(method, path, body, _access);
    if (r.$1 == 401) {
      await _refresh();
      r = await _http(method, path, body, _access);
    }
    final (int status, String text) = r;
    if (status == 409) throw const SaveConflict();
    if (status == 401) {
      throw const RemoteProblem('Please sign in again.', signedOut: true);
    }
    if (status == 403) {
      throw const RemoteProblem('This login is not allowed to do that.');
    }
    if (status >= 400) {
      throw RemoteProblem(
        'The server had a problem ($status). Try again.',
        offline: status >= 500,
      );
    }
    return text.isEmpty ? null : jsonDecode(text);
  }

  Future<AppUser> signIn(String email, String password) async {
    final (int status, String text) = await _http(
      'POST',
      '/auth/v1/token?grant_type=password',
      {'email': email.trim(), 'password': password},
      '',
    );
    if (status == 400) {
      throw const RemoteProblem('The email or password is not correct.');
    }
    if (status != 200) {
      throw RemoteProblem('Could not sign in ($status). Try again.');
    }
    final Json s = jsonDecode(text) as Json;
    _useSession(s);
    final String id = (s['user'] as Json)['id'] as String;
    final List<dynamic> rows =
        await _call('GET', '/rest/v1/members?select=name,role&user_id=eq.$id')
            as List<dynamic>;
    if (rows.isEmpty) {
      forget();
      throw const RemoteProblem('This login is not added to the shop yet.');
    }
    final Json m = rows.first as Json;
    return AppUser(m['name'] as String, m['role'] as String);
  }

  /// Records changed since [cursor]. It looks back one more minute, because a
  /// save on another phone can finish slightly later than its time stamp.
  Future<List<RemoteRecord>> fetch(String cursor) async {
    final Map<String, RemoteRecord> found = {};
    String since = cursor.isEmpty
        ? ''
        : DateTime.parse(
            cursor,
          ).toUtc().subtract(const Duration(minutes: 1)).toIso8601String();
    int limit = _page;
    while (true) {
      final String filter = since.isEmpty
          ? ''
          : '&updated_at=gte.${Uri.encodeQueryComponent(since)}';
      final List<dynamic> rows =
          await _call(
                'GET',
                '/rest/v1/docs?select=kind,id,data,version,updated_at'
                    '&order=updated_at.asc,kind.asc,id.asc&limit=$limit$filter',
              )
              as List<dynamic>;
      for (final dynamic x in rows) {
        final Json r = x as Json;
        final String key = '${r['kind']}/${r['id']}';
        found[key] = RemoteRecord(
          key,
          (r['version'] as num).toInt(),
          r['updated_at'] as String,
          r['data'] as Json,
        );
      }
      if (rows.length < limit) return found.values.toList();
      final String last = (rows.last as Json)['updated_at'] as String;
      if (last == since) {
        if (limit >= 1000) return found.values.toList();
        limit = 1000;
      }
      since = last;
    }
  }

  static String _uuid() {
    final Random r = Random.secure();
    final List<int> b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final String h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}'
        '-${h.substring(16, 20)}-${h.substring(20)}';
  }

  /// Saves everything or nothing. A weak connection is retried with the same
  /// request number, so the server never saves it twice.
  Future<void> save(List<Json> changes) async {
    final Json body = {'request': _uuid(), 'changes': changes};
    for (int i = 0; ; i++) {
      try {
        await _call('POST', '/rest/v1/rpc/save_docs', body: body);
        return;
      } on RemoteProblem catch (e) {
        if (!e.offline) rethrow;
        if (i == 2) {
          throw const RemoteProblem(
            'Could not confirm the save. Check the internet, then check the '
            'list before you save again.',
            offline: true,
          );
        }
        await Future<void>.delayed(Duration(seconds: 1 + i));
      }
    }
  }
}

/// Small files in the app's private folder on the phone.
class AppFiles {
  AppFiles(this.folder);

  /// Android gives the app a private cache folder. This sits beside it, so
  /// "Clear cache" does not remove it.
  factory AppFiles.standard() => AppFiles(
    Directory('${Directory.systemTemp.parent.path}/app_flutter/shop'),
  );

  final Directory folder;
  Future<void> _last = Future<void>.value();

  File _file(String name) => File('${folder.path}/$name.json');

  Future<Json?> read(String name) async {
    try {
      final File f = _file(name);
      if (!await f.exists()) return null;
      return jsonDecode(await f.readAsString()) as Json;
    } on FormatException {
      return null;
    }
  }

  /// One write at a time, and a half-written file never replaces a good one.
  Future<void> write(String name, Json data) {
    final String text = jsonEncode(data);
    return _last = _last.catchError((Object _) {}).then((_) async {
      await folder.create(recursive: true);
      final File temp = File('${folder.path}/$name.tmp');
      await temp.writeAsString(text, flush: true);
      await temp.rename(_file(name).path);
    });
  }

  Future<void> deleteAll() {
    return _last = _last.catchError((Object _) {}).then((_) async {
      if (await folder.exists()) await folder.delete(recursive: true);
    });
  }
}
