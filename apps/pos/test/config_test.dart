import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simpul_pos/src/config.dart';

void main() {
  test('build rilis hanya menerima HTTPS', () {
    expect(
      () => parseApiUrl('http://10.0.2.2:3001/api/v1', allowHttp: false),
      throwsA(isA<ConfigException>()),
    );
    expect(
      parseApiUrl('https://api.test/api/v1', allowHttp: false).host,
      'api.test',
    );
  });

  test('build debug menerima HTTP, tetapi bukan skema lain', () {
    expect(parseApiUrl('http://10.0.2.2:1', allowHttp: true).port, 1);
    for (final bad in ['', 'api.test', 'ftp://api.test', 'https://']) {
      expect(
        () => parseApiUrl(bad, allowHttp: true),
        throwsA(isA<ConfigException>()),
        reason: bad,
      );
    }
  });

  test('appVersion sama dengan pubspec.yaml', () {
    expect(
      File('pubspec.yaml').readAsLinesSync(),
      contains('version: $appVersion'),
    );
  });
}
