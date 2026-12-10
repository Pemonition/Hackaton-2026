import 'dart:convert';

import 'package:http/http.dart' as http;

const _configuredApiBaseUrl = String.fromEnvironment('API_BASE_URL');

/// The API lives on the same origin that serves the panel (Spring serves the Flutter build), so by default the
/// panel calls its own origin: it works on localhost, from another device on the LAN and on Render alike.
/// Pass `--dart-define=API_BASE_URL=http://localhost:8080` only for `flutter run` against a separate API.
final String apiBaseUrl =
    _configuredApiBaseUrl.isNotEmpty ? _configuredApiBaseUrl : Uri.base.origin;

/// Thin JSON client for the SignalX API. Every panel call goes through here.
class ApiClient {
  ApiClient(this.token);

  final String token;

  Map<String, String> get _headers => {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };

  Future<dynamic> get(String path) async {
    final response = await http.get(
      Uri.parse('$apiBaseUrl$path'),
      headers: _headers,
    );
    return _decode(response);
  }

  Future<dynamic> post(String path, [Map<String, dynamic>? body]) async {
    final response = await http.post(
      Uri.parse('$apiBaseUrl$path'),
      headers: _headers,
      body: jsonEncode(body ?? {}),
    );
    return _decode(response);
  }

  dynamic _decode(http.Response response) {
    final text = utf8.decode(response.bodyBytes);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return text.isEmpty ? null : jsonDecode(text);
    }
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
