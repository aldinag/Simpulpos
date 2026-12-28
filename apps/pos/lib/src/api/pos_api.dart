import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';

sealed class ApiFailure implements Exception {
  const ApiFailure();
}

/// Server tidak menjawab: tidak ada jaringan, koneksi ditolak, atau timeout.
class ServerUnreachable extends ApiFailure {
  const ServerUnreachable();
}

/// Server menjawab, tetapi bukan dengan hasil yang diharapkan.
class ApiError extends ApiFailure {
  const ApiError(this.status, this.code, {this.retryAfter});

  final int status;
  final String code;
  final Duration? retryAfter;

  bool get isDeviceRevoked => status == 401 && code == 'DEVICE_REVOKED';

  // Sengaja hanya status dan kode, supaya isi respons tidak ikut ke log.
  @override
  String toString() => 'ApiError($status, $code)';
}

class PosApi {
  PosApi({
    required this.baseUrl,
    required this._client,
    this.timeout = const Duration(seconds: 8),
  });

  final Uri baseUrl;
  final Duration timeout;
  final http.Client _client;

  Future<RegisteredDevice> registerDevice({
    required String code,
    required String platform,
    required String appVersion,
  }) => _send(
    'POST',
    'devices/register',
    body: {'code': code, 'platform': platform, 'app_version': appVersion},
    parse: RegisteredDevice.fromJson,
  );

  Future<DeviceCashiers> cashiers(String deviceToken) => _send(
    'GET',
    'devices/me/cashiers',
    token: deviceToken,
    parse: DeviceCashiers.fromJson,
  );

  Future<CashierLogin> pinLogin({
    required String deviceToken,
    required String userId,
    required String pin,
    Duration? timeout,
  }) => _send(
    'POST',
    'auth/pin-login',
    token: deviceToken,
    body: {'user_id': userId, 'pin': pin},
    timeout: timeout,
    parse: CashierLogin.fromJson,
  );

  /// Gagal dengan 401 jika sesi kasir sudah tidak berlaku.
  Future<void> checkSession(String accessToken) =>
      _send('GET', 'me', token: accessToken, parse: (_) {});

  Future<void> logout(String accessToken) =>
      _send('POST', 'auth/logout', token: accessToken, parse: (_) {});

  Future<T> _send<T>(
    String method,
    String path, {
    String? token,
    Json? body,
    Duration? timeout,
    required T Function(Json) parse,
  }) async {
    final request = http.Request(
      method,
      baseUrl.replace(
        pathSegments: [
          ...baseUrl.pathSegments.where((s) => s.isNotEmpty),
          ...path.split('/'),
        ],
      ),
    );
    // Redirect bisa membawa token ke alamat lain atau turun ke HTTP.
    request.followRedirects = false;
    request.headers['Accept'] = 'application/json, application/problem+json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout ?? this.timeout);
    } on TimeoutException {
      throw const ServerUnreachable();
    } on http.ClientException {
      throw const ServerUnreachable();
    } on IOException {
      // Misalnya TLS gagal, yang tidak dibungkus oleh package http.
      throw const ServerUnreachable();
    }

    final json = _decode(response);
    if (response.statusCode < 200 || response.statusCode > 299) {
      final code = json?['code'];
      throw ApiError(
        response.statusCode,
        code is String ? code : 'UNKNOWN',
        retryAfter: _retryAfter(response),
      );
    }
    try {
      if (response.statusCode == 204) return parse(const {});
      return parse(json!);
    } on TypeError {
      throw ApiError(response.statusCode, 'BAD_RESPONSE');
    }
  }

  static Json? _decode(http.Response response) {
    try {
      final value = jsonDecode(utf8.decode(response.bodyBytes));
      return value is Json ? value : null;
    } on FormatException {
      return null;
    }
  }

  static Duration? _retryAfter(http.Response response) {
    final seconds = int.tryParse(response.headers['retry-after'] ?? '');
    return seconds == null || seconds < 0 ? null : Duration(seconds: seconds);
  }
}
