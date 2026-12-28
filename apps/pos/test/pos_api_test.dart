import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:simpul_pos/src/api/pos_api.dart';

import 'support/fakes.dart';

PosApi api(Future<http.Response> Function(http.Request) handler) => PosApi(
  baseUrl: Uri.parse('https://api.test/api/v1'),
  client: MockClient(handler),
  timeout: const Duration(milliseconds: 50),
);

Matcher apiError(int status, String code) => throwsA(
  isA<ApiError>()
      .having((e) => e.status, 'status', status)
      .having((e) => e.code, 'code', code),
);

void main() {
  test(
    'register mengirim kode tanpa token dan tanpa mengikuti redirect',
    () async {
      late http.Request sent;
      final result = await api((request) async {
        sent = request;
        return json(201, {
          'device_token': 'tok',
          'device': {'id': 'd', 'name': 'Kasir Depan', 'receipt_prefix': 'A'},
          'outlet': {'id': 'o', 'code': 'K', 'name': 'Kemang'},
          'tenant': {'id': 't', 'name': 'Kopi Senja'},
        });
      }).registerDevice(code: 'ABCD2345', platform: 'android', appVersion: '1');

      expect(sent.method, 'POST');
      expect(sent.url.toString(), 'https://api.test/api/v1/devices/register');
      expect(sent.headers.containsKey('Authorization'), isFalse);
      expect(sent.followRedirects, isFalse);
      expect(jsonDecode(sent.body), {
        'code': 'ABCD2345',
        'platform': 'android',
        'app_version': '1',
      });
      expect(result.token, 'tok');
      expect(result.info.businessName, 'Kopi Senja');
    },
  );

  test('pin-login memakai device token', () async {
    late http.Request sent;
    final login = await api((request) async {
      sent = request;
      return json(200, {
        'access_token': 'a',
        'expires_in': 43200,
        'user': siti,
        'permissions': ['order.create'],
      });
    }).pinLogin(deviceToken: 'tok', userId: 'u-siti', pin: '1234');

    expect(sent.headers['Authorization'], 'Bearer tok');
    expect(jsonDecode(sent.body), {'user_id': 'u-siti', 'pin': '1234'});
    expect(login.expiresIn, const Duration(hours: 12));
    expect(login.permissions, ['order.create']);
  });

  test(
    'error dari server dipetakan ke status, kode, dan Retry-After',
    () async {
      await expectLater(
        api((_) async => problem(401, 'INVALID_PIN')).cashiers('t'),
        apiError(401, 'INVALID_PIN'),
      );
      await expectLater(
        api((_) async => problem(429, 'RATE_LIMITED', retryAfter: '90'))
            .cashiers('t'),
        throwsA(
          isA<ApiError>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 90),
          ),
        ),
      );
      await expectLater(
        api((_) async => http.Response('<html>', 502)).cashiers('t'),
        apiError(502, 'UNKNOWN'),
      );
      await expectLater(
        api((_) async => http.Response('', 302)).cashiers('t'),
        apiError(302, 'UNKNOWN'),
      );
    },
  );

  test('hanya 401 DEVICE_REVOKED yang berarti perangkat dicabut', () {
    expect(const ApiError(401, 'DEVICE_REVOKED').isDeviceRevoked, isTrue);
    expect(const ApiError(401, 'UNAUTHENTICATED').isDeviceRevoked, isFalse);
    expect(const ApiError(500, 'DEVICE_REVOKED').isDeviceRevoked, isFalse);
  });

  test('jawaban 200 yang tidak sesuai kontrak bukan offline', () async {
    for (final body in ['<html>login wifi</html>', '{}', '[]']) {
      await expectLater(
        api((_) async => http.Response(body, 200)).cashiers('t'),
        apiError(200, 'BAD_RESPONSE'),
        reason: body,
      );
    }
  });

  test(
    'koneksi gagal, TLS gagal, dan timeout berarti tidak terjangkau',
    () async {
      final failures = <Future<http.Response> Function(http.Request)>[
        (_) async => throw http.ClientException('x'),
        (_) async => throw const SocketException('x'),
        (_) async => throw const HandshakeException('x'),
        (_) => Completer<http.Response>().future,
      ];
      for (final failure in failures) {
        await expectLater(
          api(failure).cashiers('t'),
          throwsA(isA<ServerUnreachable>()),
        );
      }
    },
  );
}
