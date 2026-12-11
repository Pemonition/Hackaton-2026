import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const _configuredApiBaseUrl = String.fromEnvironment('API_BASE_URL');

/// The API lives on the same origin that serves the panel (Spring serves the Flutter build), so by default the
/// panel calls its own origin: it works on localhost, from another device on the LAN and on Render alike.
/// Pass `--dart-define=API_BASE_URL=http://localhost:8080` only for `flutter run` against a separate API.
final String apiBaseUrl =
    _configuredApiBaseUrl.isNotEmpty ? _configuredApiBaseUrl : Uri.base.origin;

/// Thin JSON client for the SignalX API. Every panel call goes through here.
class ApiClient {
  ApiClient(this.token, {this.onUnauthorized});

  final String token;

  /// Called when the API answers 401 (expired or revoked token) so the panel can return to sign-in.
  final FutureOr<void> Function()? onUnauthorized;

  Map<String, String> get _headers => {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };

  Future<dynamic> get(String path) async => _decode(
        await _send(
          () => http.get(Uri.parse('$apiBaseUrl$path'), headers: _headers),
        ),
      );

  Future<dynamic> post(String path, [Map<String, dynamic>? body]) async =>
      _decode(
        await _send(
          () => http.post(
            Uri.parse('$apiBaseUrl$path'),
            headers: _headers,
            body: jsonEncode(body ?? {}),
          ),
        ),
      );

  /// Network failures become a readable message (instead of "ClientException: XMLHttpRequest error")
  /// and are counted in [apiHealth].
  Future<http.Response> _send(Future<http.Response> Function() call) async {
    try {
      return await call();
    } on http.ClientException {
      _recordFailure();
      throw ApiException(
        0,
        'Sem conexão com a API. O painel tenta de novo sozinho em instantes.',
      );
    }
  }

  Future<dynamic> _decode(http.Response response) async {
    final text = utf8.decode(response.bodyBytes);
    if (response.statusCode >= 500) {
      _recordFailure();
    } else {
      _recordSuccess();
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return text.isEmpty ? null : jsonDecode(text);
    }
    if (response.statusCode == 401) await onUnauthorized?.call();
    var message = 'Erro ${response.statusCode}';
    try {
      final body = jsonDecode(text) as Map<String, dynamic>;
      message = (body['detail'] ?? body['message'] ?? message).toString();
    } on FormatException {
      // Keep the status message.
    }
    throw ApiException(response.statusCode, message);
  }
}

/// How the API has been answering the panel: when it last answered and how many calls in a row failed.
/// Drives the "Ao vivo / Reconectando…" pill and keeps transient error banners quiet.
@immutable
class ApiHealth {
  const ApiHealth({this.lastOk, this.failures = 0});

  final DateTime? lastOk;
  final int failures;
}

final apiHealth = ValueNotifier<ApiHealth>(const ApiHealth());

void _recordSuccess() =>
    apiHealth.value = ApiHealth(lastOk: DateTime.now(), failures: 0);

void _recordFailure() => apiHealth.value = ApiHealth(
      lastOk: apiHealth.value.lastOk,
      failures: apiHealth.value.failures + 1,
    );

/// Keeps the JWT across page reloads (localStorage on the web) so F5 does not sign the user out.
class SessionStore {
  static const _tokenKey = 'auth.token';

  static Future<String?> readToken() async =>
      (await SharedPreferences.getInstance()).getString(_tokenKey);

  static Future<void> saveToken(String token) async =>
      (await SharedPreferences.getInstance()).setString(_tokenKey, token);

  static Future<void> clear() async =>
      (await SharedPreferences.getInstance()).remove(_tokenKey);
}

/// Loads the signed-in profile; returns null when the token is no longer accepted.
Future<Map<String, dynamic>?> fetchProfile(String token) async {
  final response = await http.get(
    Uri.parse('$apiBaseUrl/api/me'),
    headers: {'Authorization': 'Bearer $token'},
  );
  if (response.statusCode != 200) return null;
  return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
}

class ApiException implements Exception {
  ApiException(this.status, this.message);

  final int status;
  final String message;

  @override
  String toString() => message;
}

String formatTime(String? iso) {
  if (iso == null) return '—';
  final time = DateTime.parse(iso).toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
}

String formatPercent(num? value) =>
    value == null ? '—' : '${(value * 100).toStringAsFixed(0)}%';

String formatSeconds(num? value) {
  if (value == null) return '—';
  if (value >= 60) {
    final totalSeconds = value.round();
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes min ${seconds.toString().padLeft(2, '0')} s';
  }
  return '${value.toStringAsFixed(1).replaceAll('.', ',')} s';
}
