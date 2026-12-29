import 'dart:convert';

import '../api/models.dart';
import '../storage/secure_store.dart';
import 'pin_hasher.dart';

/// Kasir harus login online lagi setelah selama ini (keputusan Owner K2).
const offlineWindow = Duration(days: 7);

const maxOfflineFailures = 5;

/// Koreksi jam otomatis bisa memundurkan jam sedikit. Lebih dari ini dianggap
/// jamnya diubah.
const clockTolerance = Duration(minutes: 5);

enum OfflineDenial {
  /// Belum pernah login online di tablet ini, atau verifier-nya sudah dihapus.
  notEnrolled,
  expired,
  tooManyFailures,

  /// Jam tablet lebih awal dari waktu yang pernah tercatat.
  clockMovedBack,
}

sealed class OfflineResult {
  const OfflineResult();
}

class OfflineAccepted extends OfflineResult {
  const OfflineAccepted(this.cashier, this.permissions);
  final Cashier cashier;
  final List<String> permissions;
}

class OfflineWrongPin extends OfflineResult {
  const OfflineWrongPin(this.attemptsLeft);
  final int attemptsLeft;
}

class OfflineDenied extends OfflineResult {
  const OfflineDenied(this.reason);
  final OfflineDenial reason;
}

class _Verifier {
  _Verifier({
    required this.cashier,
    required this.permissions,
    required this.pin,
    required this.lastOnlineAt,
    required this.latestSeenAt,
    this.failures = 0,
  });

  factory _Verifier.fromJson(Json json) => _Verifier(
    cashier: Cashier.fromJson(json['cashier'] as Json),
    permissions: [...(json['permissions'] as List).cast<String>()],
    pin: PinHash.fromJson(json['pin'] as Json),
    lastOnlineAt: json['last_online_at'] as int,
    latestSeenAt: json['latest_seen_at'] as int,
    failures: json['failures'] as int,
  );

  final Cashier cashier;
  final List<String> permissions;
  final PinHash pin;

  /// Milidetik sejak epoch, jadi zona waktu tidak berpengaruh.
  final int lastOnlineAt;
  int latestSeenAt;
  int failures;

  Json toJson() => {
    'cashier': cashier.toJson(),
    'permissions': permissions,
    'pin': pin.toJson(),
    'last_online_at': lastOnlineAt,
    'latest_seen_at': latestSeenAt,
    'failures': failures,
  };
}

/// Aturan login tanpa internet. Semua perubahan ditulis ke penyimpanan aman
/// sebelum hasilnya dipakai.
class OfflineVault {
  OfflineVault({
    required this._store,
    required this._hasher,
    required this._now,
    this.minimumCheckTime = const Duration(milliseconds: 300),
  });

  static const _key = 'offline_verifiers';

  final SecureStore _store;
  final PinHasher _hasher;
  final DateTime Function() _now;

  /// SharedPreferences Android baru menulis ke disk sesaat setelah `write`
  /// selesai. Hasil ditahan selama ini, supaya mematikan aplikasi begitu
  /// jawaban "salah" muncul tidak mengembalikan jatah percobaan.
  final Duration minimumCheckTime;

  Map<String, _Verifier>? _cache;
  Future<void> _tail = Future.value();

  /// Naik setiap kali verifier kasir dibatalkan, supaya pendaftaran yang masih
  /// menghitung hash tidak menulis ulang verifier yang baru dihapus.
  final _revisions = <String, int>{};
  int _wipes = 0;

  /// Versi PIN yang verifier-nya sedang dibuat.
  final _enrolling = <String, String>{};

  /// Kasir yang masih bisa login tanpa internet sekarang.
  Future<Set<String>> available() => _locked(() async {
    final all = await _load();
    return {
      for (final MapEntry(:key, :value) in all.entries)
        if (_denial(value) == null) key,
    };
  });

  /// Dipanggil setelah login online berhasil.
  Future<void> enroll(CashierLogin login, String pin) async {
    final id = login.cashier.id;
    final onlineAt = _now().millisecondsSinceEpoch;
    // PIN lama tidak boleh tetap berlaku jika proses ini terputus.
    final removed = remove(id);
    final revision = _revisions[id];
    final wipes = _wipes;
    _enrolling[id] = login.cashier.pinVersion;
    final PinHash hash;
    try {
      await removed;
      hash = await _hasher.create(pin);
    } finally {
      if (_revisions[id] == revision) _enrolling.remove(id);
    }
    await _locked(() async {
      if (_revisions[id] != revision || _wipes != wipes) return;
      final all = await _load();
      all[id] = _Verifier(
        cashier: login.cashier,
        permissions: login.permissions,
        pin: hash,
        lastOnlineAt: onlineAt,
        latestSeenAt: onlineAt,
      );
      await _save();
    });
  }

  Future<OfflineResult> check(String userId, String pin) => _locked(() async {
    final verifier = (await _load())[userId];
    if (verifier == null) return const OfflineDenied(OfflineDenial.notEnrolled);

    final denial = _denial(verifier);
    _observe(verifier);
    if (denial != null) {
      await _save();
      return OfflineDenied(denial);
    }

    // Dicatat sebelum diperiksa: mematikan aplikasi tidak menghapus percobaan.
    verifier.failures++;
    await _save();
    final settled = Future<void>.delayed(minimumCheckTime);
    final matches = await _hasher.matches(pin, verifier.pin);
    await settled;
    if (!matches) {
      return OfflineWrongPin(maxOfflineFailures - verifier.failures);
    }

    verifier.failures = 0;
    await _save();
    return OfflineAccepted(verifier.cashier, verifier.permissions);
  });

  Future<void> remove(String userId) {
    _revisions.update(userId, (n) => n + 1, ifAbsent: () => 1);
    return _locked(() async {
      if ((await _load()).remove(userId) != null) await _save();
    });
  }

  /// Menghapus verifier kasir yang tidak lagi ada di daftar online atau yang
  /// PIN-nya sudah diganti. `pinVersions` berisi versi PIN per ID kasir.
  Future<void> retain(Map<String, String> pinVersions) {
    _enrolling.removeWhere((id, version) {
      if (pinVersions[id] == version) return false;
      _revisions[id] = _revisions[id]! + 1;
      return true;
    });
    return _locked(() async {
      final all = await _load();
      final before = all.length;
      all.removeWhere((id, v) => pinVersions[id] != v.cashier.pinVersion);
      if (all.length != before) await _save();
    });
  }

  /// Mencatat waktu sekarang, supaya jam yang dimundurkan nanti ketahuan.
  Future<void> observeClock() => _locked(() async {
    final all = await _load();
    var changed = false;
    for (final verifier in all.values) {
      changed = _observe(verifier) || changed;
    }
    if (changed) await _save();
  });

  /// Menghapus seluruh isi penyimpanan aman, bukan hanya verifier.
  Future<void> wipeStore() {
    _wipes++;
    return _locked(() async {
      _cache = {};
      await _store.deleteAll();
    });
  }

  OfflineDenial? _denial(_Verifier verifier) {
    final now = _now().millisecondsSinceEpoch;
    if (now + clockTolerance.inMilliseconds < verifier.latestSeenAt) {
      return OfflineDenial.clockMovedBack;
    }
    final latest = now > verifier.latestSeenAt ? now : verifier.latestSeenAt;
    if (latest - verifier.lastOnlineAt > offlineWindow.inMilliseconds) {
      return OfflineDenial.expired;
    }
    if (verifier.failures >= maxOfflineFailures) {
      return OfflineDenial.tooManyFailures;
    }
    return null;
  }

  bool _observe(_Verifier verifier) {
    final now = _now().millisecondsSinceEpoch;
    if (now <= verifier.latestSeenAt) return false;
    verifier.latestSeenAt = now;
    return true;
  }

  Future<Map<String, _Verifier>> _load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final raw = await _store.read(_key);
    return _cache = _decode(raw);
  }

  static Map<String, _Verifier> _decode(String? raw) {
    if (raw == null) return {};
    try {
      return {
        for (final MapEntry(:key, :value) in (jsonDecode(raw) as Json).entries)
          key: _Verifier.fromJson(value as Json),
      };
    } on FormatException {
      return {};
    } on TypeError {
      return {};
    }
  }

  Future<void> _save() async {
    try {
      await _store.write(_key, jsonEncode(_cache));
    } catch (_) {
      // Isi memori tidak boleh berbeda dari yang tersimpan.
      _cache = null;
      rethrow;
    }
  }

  Future<T> _locked<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }
}
