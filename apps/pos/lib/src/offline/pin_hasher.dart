import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

/// Hash PIN beserta parameternya, supaya parameter bisa dinaikkan tanpa
/// membatalkan verifier lama.
class PinHash {
  const PinHash({
    required this.memory,
    required this.iterations,
    required this.parallelism,
    required this.salt,
    required this.hash,
  });

  factory PinHash.fromJson(Map<String, dynamic> json) => PinHash(
    memory: json['m'] as int,
    iterations: json['t'] as int,
    parallelism: json['p'] as int,
    salt: base64Decode(json['salt'] as String),
    hash: base64Decode(json['hash'] as String),
  );

  /// KiB.
  final int memory;
  final int iterations;
  final int parallelism;
  final List<int> salt;
  final List<int> hash;

  Map<String, dynamic> toJson() => {
    'm': memory,
    't': iterations,
    'p': parallelism,
    'salt': base64Encode(salt),
    'hash': base64Encode(hash),
  };
}

abstract interface class PinHasher {
  Future<PinHash> create(String pin);
  Future<bool> matches(String pin, PinHash expected);
}

/// Argon2id di isolate terpisah, supaya layar tidak tersendat.
///
/// 19 MiB dan 2 putaran adalah batas minimum OWASP. PIN hanya punya paling
/// banyak sejuta kombinasi, jadi parameter lebih berat tidak banyak menolong
/// jika Keystore bobol, tetapi memperlambat login di tablet murah.
class Argon2PinHasher implements PinHasher {
  const Argon2PinHasher();

  static const memory = 19456;
  static const iterations = 2;
  static const parallelism = 1;
  static const _length = 32;

  @override
  Future<PinHash> create(String pin) async {
    final random = Random.secure();
    final salt = List.generate(16, (_) => random.nextInt(256));
    return PinHash(
      memory: memory,
      iterations: iterations,
      parallelism: parallelism,
      salt: salt,
      hash: await _derive(pin, salt, memory, iterations, parallelism, _length),
    );
  }

  @override
  Future<bool> matches(String pin, PinHash expected) async {
    final actual = await _derive(
      pin,
      expected.salt,
      expected.memory,
      expected.iterations,
      expected.parallelism,
      expected.hash.length,
    );
    var difference = 0;
    for (var i = 0; i < actual.length; i++) {
      difference |= actual[i] ^ expected.hash[i];
    }
    return difference == 0;
  }

  static Future<List<int>> _derive(
    String pin,
    List<int> salt,
    int memory,
    int iterations,
    int parallelism,
    int length,
  ) => Isolate.run(() async {
    final key = await DartArgon2id(
      memory: memory,
      iterations: iterations,
      parallelism: parallelism,
      hashLength: length,
      maxIsolates: 0,
    ).deriveKey(secretKey: SecretKey(utf8.encode(pin)), nonce: salt);
    return key.extractBytes();
  });
}
