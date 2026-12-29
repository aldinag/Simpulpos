import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../api/models.dart';
import '../api/pos_api.dart';
import '../config.dart';
import '../offline/offline_vault.dart';
import '../offline/pin_hasher.dart';
import '../storage/secure_store.dart';
import 'session_state.dart';

final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);

final secureStoreProvider = Provider<SecureStore>(
  (_) => const KeystoreSecureStore(),
);

final posApiProvider = Provider<PosApi>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return PosApi(baseUrl: apiUrlFromEnvironment(), client: client);
});

final offlineVaultProvider = Provider<OfflineVault>(
  (ref) => OfflineVault(
    store: ref.watch(secureStoreProvider),
    hasher: const Argon2PinHasher(),
    now: ref.watch(clockProvider),
  ),
);

final sessionControllerProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);

/// Pemilik satu-satunya status pairing, daftar kasir, dan sesi kasir.
class SessionController extends Notifier<SessionState> {
  static const pollInterval = Duration(seconds: 15);

  /// Dipakai saat server sudah diketahui tidak terjangkau, supaya kasir tidak
  /// menunggu lama sebelum PIN-nya diperiksa di tablet.
  static const offlineProbeTimeout = Duration(seconds: 2);

  /// Sama dengan masa berlaku sesi kasir dari server.
  static const offlineSessionLength = Duration(hours: 12);

  static const _defaultLock = Duration(minutes: 1);

  static const _tokenKey = 'device_token';
  static const _deviceKey = 'device';
  static const _cashiersKey = 'cashiers';

  String? _token;
  Timer? _poll;
  Timer? _expiry;

  /// Jumlah login online, untuk mengenali daftar kasir yang diminta sebelumnya.
  int _logins = 0;

  /// Tetap berlaku saat kasir keluar masuk layar PIN.
  final _lockedUntil = <String, DateTime>{};

  /// Selesai saat verifier kasir yang baru login sudah tersimpan.
  @visibleForTesting
  Future<void> enrollment = Future.value();

  PosApi get _api => ref.read(posApiProvider);
  SecureStore get _store => ref.read(secureStoreProvider);
  OfflineVault get _vault => ref.read(offlineVaultProvider);
  DateTime _now() => ref.read(clockProvider)();

  @override
  SessionState build() {
    ref.onDispose(() {
      _poll?.cancel();
      _expiry?.cancel();
    });
    unawaited(Future(_restore));
    return const SessionState();
  }

  Future<void> _restore() async {
    String? token;
    DeviceInfo? device;
    List<Cashier>? cashiers;
    var ready = const <String>{};
    try {
      token = await _store.read(_tokenKey);
      device = _parse(
        await _store.read(_deviceKey),
        (json) => DeviceInfo.fromJson(json as Json),
      );
      cashiers = _parse(
        await _store.read(_cashiersKey),
        (json) => [
          for (final item in json as List) Cashier.fromJson(item as Json),
        ],
      );
      await _vault.observeClock();
      ready = await _vault.available();
    } catch (error) {
      // Tanpa penyimpanan aman tablet tidak bisa dipakai, jadi kembali ke
      // pairing. Jenis errornya saja yang dicatat.
      debugPrint('Penyimpanan aman gagal dibaca: ${error.runtimeType}');
    }
    if (!ref.mounted) return;
    // Kosong berarti perangkat dicabut tetapi penyimpanannya gagal dihapus.
    if (token == null || token.isEmpty || device == null) {
      state = const SessionState(restoring: false);
      return;
    }
    _token = token;
    state = SessionState(
      restoring: false,
      device: device,
      cashiers: cashiers,
      offlineReady: ready,
    );
    _startPolling();
    await refresh();
  }

  static T? _parse<T>(String? raw, T Function(Object?) parse) {
    if (raw == null) return null;
    try {
      return parse(jsonDecode(raw));
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  /// Dipanggil saat aplikasi masuk ke latar belakang atau kembali.
  void setActive(bool active) {
    if (!active) {
      _poll?.cancel();
    } else if (_token != null) {
      _startPolling();
      unawaited(refresh());
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(pollInterval, (_) => unawaited(refresh()));
  }

  Future<PairResult> pair(String code) async {
    final RegisteredDevice registered;
    try {
      registered = await _api.registerDevice(
        code: code,
        platform: platformName(),
        appVersion: appVersion,
      );
    } on ApiFailure catch (failure) {
      return PairFailed(failure);
    }
    try {
      await _vault.wipeStore();
      await _store.write(_deviceKey, jsonEncode(registered.info.toJson()));
      // Terakhir, karena token menandakan pairing sudah lengkap.
      await _store.write(_tokenKey, registered.token);
    } catch (_) {
      return const PairNotSaved();
    }
    if (!ref.mounted) return const PairSucceeded();
    _token = registered.token;
    state = SessionState(
      restoring: false,
      device: registered.info,
      connection: Connection.online,
    );
    _startPolling();
    unawaited(refresh());
    return const PairSucceeded();
  }

  /// Memuat ulang daftar kasir. Sekaligus memeriksa koneksi, pencabutan
  /// perangkat, dan masa berlaku sesi kasir.
  Future<void> refresh() async {
    final token = _token;
    if (token == null || state.refreshing) return;
    _endExpiredSession();
    state = state.copyWith(refreshing: true);
    try {
      await _guardStorage(_vault.observeClock);
      final logins = _logins;
      final result = await _api.cashiers(token);
      if (_token != token || !ref.mounted) return;
      // Daftar ini bisa memuat versi PIN yang lebih lama dari login barusan.
      if (_logins != logins) return;
      await _applyCashiers(token, result);
      await _checkSession(token);
    } on ApiFailure catch (failure) {
      if (_token != token || !ref.mounted) return;
      if (failure is ApiError && failure.isDeviceRevoked) {
        await _forgetDevice();
        return;
      }
      state = state.copyWith(
        connection: _connectionAfter(failure),
        listError: () => failure,
      );
    } finally {
      if (_token == token && ref.mounted) {
        await _updateOfflineReady();
        if (_token == token && ref.mounted) {
          state = state.copyWith(refreshing: false);
        }
      }
    }
  }

  Future<void> _applyCashiers(String token, DeviceCashiers result) async {
    final device = DeviceInfo(
      deviceName: result.deviceName,
      outletName: result.outletName,
      businessName: state.device!.businessName,
    );
    final pinVersions = {
      for (final cashier in result.cashiers) cashier.id: cashier.pinVersion,
    };
    state = state.copyWith(
      device: device,
      cashiers: result.cashiers,
      connection: Connection.online,
      listError: () => null,
    );
    final active = state.session?.cashier ?? state.selected;
    if (active != null && !pinVersions.containsKey(active.id)) {
      _leaveCashier(SessionNotice.cashierRemoved);
    } else if (state.session
        case CashierSession(isOffline: true, :final cashier)
        when cashier.pinVersion != pinVersions[cashier.id]) {
      // Sesi offline tidak dikenal server, jadi PIN yang diganti diperiksa di sini.
      _leaveCashier(SessionNotice.sessionEnded);
    }
    await _guardStorage(() async {
      await _vault.retain(pinVersions);
      if (_token != token) return;
      await _store.write(_deviceKey, jsonEncode(device.toJson()));
      if (_token != token) return;
      await _store.write(
        _cashiersKey,
        jsonEncode([for (final c in result.cashiers) c.toJson()]),
      );
    });
  }

  /// Sesi bisa dicabut server sebelum habis, misalnya karena PIN diganti.
  Future<void> _checkSession(String token) async {
    final session = state.session;
    final accessToken = session?.accessToken;
    if (_token != token || accessToken == null) return;
    try {
      await _api.checkSession(accessToken);
    } on ApiError catch (error) {
      if (error.isDeviceRevoked) rethrow;
      if (error.status == 401 && identical(state.session, session)) {
        _leaveCashier(SessionNotice.sessionEnded);
      }
    } on ServerUnreachable {
      // Diperiksa lagi di putaran berikutnya.
    }
  }

  void selectCashier(Cashier cashier) =>
      state = state.copyWith(selected: () => cashier, notice: () => null);

  void backToCashiers() => _leaveCashier(null);

  /// Sisa waktu kunci dari server untuk kasir ini.
  Duration lockRemaining(String userId) {
    final until = _lockedUntil[userId];
    if (until == null) return Duration.zero;
    final left = until.difference(_now());
    return left.isNegative ? Duration.zero : left;
  }

  Future<PinResult> submitPin(String pin) async {
    final token = _token;
    final cashier = state.selected;
    if (token == null || cashier == null) return const PinCancelled();
    bool cancelled() =>
        !ref.mounted || _token != token || !identical(state.selected, cashier);

    final CashierLogin login;
    try {
      login = await _api.pinLogin(
        deviceToken: token,
        userId: cashier.id,
        pin: pin,
        timeout: state.connection == Connection.offline
            ? offlineProbeTimeout
            : null,
      );
    } on ServerUnreachable {
      if (cancelled()) return const PinCancelled();
      state = state.copyWith(connection: Connection.offline);
      return _checkOffline(cashier, pin, cancelled, serverTrouble: false);
    } on ApiError catch (error) {
      if (!ref.mounted || _token != token) return const PinCancelled();
      if (error.isDeviceRevoked) {
        await _forgetDevice();
        return const PinCancelled();
      }
      state = state.copyWith(connection: _connectionAfter(error));
      if (error.status == 401 && error.code == 'INVALID_PIN') {
        await _guardStorage(() => _vault.remove(cashier.id));
        await _updateOfflineReady();
        return cancelled() ? const PinCancelled() : const PinWrong();
      }
      if (error.status == 429) {
        final wait = error.retryAfter ?? _defaultLock;
        _lockedUntil[cashier.id] = _now().add(wait);
        return PinLocked(wait);
      }
      if (cancelled()) return const PinCancelled();
      // Layanan login mati (503) atau API di balik proxy mati (502, 504), bukan
      // PIN ditolak. Toko tetap harus bisa berjualan. Status lain tidak pernah
      // dianggap offline.
      if (const {502, 503, 504}.contains(error.status)) {
        return _checkOffline(cashier, pin, cancelled, serverTrouble: true);
      }
      return PinServerError(error);
    }

    _logins++;
    if (cancelled()) {
      unawaited(_logout(login.accessToken));
      return const PinCancelled();
    }
    _lockedUntil.remove(cashier.id);
    _startSession(
      CashierSession(
        cashier: login.cashier,
        permissions: login.permissions,
        accessToken: login.accessToken,
        expiresAt: _now().add(login.expiresIn),
      ),
      login.expiresIn,
      connection: Connection.online,
    );
    // Kasir tidak perlu menunggu hash untuk mulai bekerja.
    enrollment = _guardStorage(() => _vault.enroll(login, pin)).then((_) async {
      if (ref.mounted && _token == token) await _updateOfflineReady();
    });
    return const PinAccepted();
  }

  Future<PinResult> _checkOffline(
    Cashier cashier,
    String pin,
    bool Function() cancelled, {
    required bool serverTrouble,
  }) async {
    final OfflineResult result;
    try {
      result = await _vault.check(cashier.id, pin);
    } catch (error) {
      debugPrint('Verifier gagal diperiksa: ${error.runtimeType}');
      return const PinStorageError();
    }
    if (cancelled()) return const PinCancelled();
    switch (result) {
      case OfflineAccepted(:final cashier, :final permissions):
        _startSession(
          CashierSession(
            cashier: cashier,
            permissions: permissions,
            expiresAt: _now().add(offlineSessionLength),
          ),
          offlineSessionLength,
        );
        return const PinAccepted();
      case OfflineWrongPin(:final attemptsLeft):
        await _updateOfflineReady();
        return PinWrong(offlineAttemptsLeft: attemptsLeft);
      case OfflineDenied(:final reason):
        await _updateOfflineReady();
        return PinOfflineDenied(reason, serverTrouble: serverTrouble);
    }
  }

  void _startSession(
    CashierSession session,
    Duration length, {
    Connection? connection,
  }) {
    _expiry?.cancel();
    // Timer tetap berjalan walau jam tablet diubah.
    _expiry = Timer(length, () => _leaveCashier(SessionNotice.sessionEnded));
    state = state.copyWith(
      session: () => session,
      selected: () => null,
      notice: () => null,
      connection: connection,
    );
  }

  /// Timer bisa tertunda saat tablet tidur, jadi jam juga diperiksa.
  void _endExpiredSession() {
    final session = state.session;
    if (session != null && !_now().isBefore(session.expiresAt)) {
      _leaveCashier(SessionNotice.sessionEnded);
    }
  }

  void switchCashier() {
    final accessToken = state.session?.accessToken;
    if (accessToken != null) unawaited(_logout(accessToken));
    _leaveCashier(null);
  }

  /// Upaya terbaik saja: login kasir berikutnya juga mencabut sesi lama.
  Future<void> _logout(String accessToken) async {
    try {
      await _api.logout(accessToken);
    } on ApiFailure {
      return;
    }
  }

  void _leaveCashier(SessionNotice? notice) {
    _expiry?.cancel();
    state = state.copyWith(
      session: () => null,
      selected: () => null,
      notice: () => notice,
    );
  }

  Future<void> _forgetDevice() async {
    _token = null;
    _poll?.cancel();
    _expiry?.cancel();
    _lockedUntil.clear();
    state = const SessionState(
      restoring: false,
      notice: SessionNotice.deviceRevoked,
    );
    await _guardStorage(() async {
      try {
        await _vault.wipeStore();
      } catch (_) {
        await _store.write(_tokenKey, '');
        rethrow;
      }
    });
  }

  Future<void> _updateOfflineReady() => _guardStorage(() async {
    final ready = await _vault.available();
    if (ref.mounted && _token != null) {
      state = state.copyWith(offlineReady: ready);
    }
  });

  static Connection _connectionAfter(ApiFailure failure) => switch (failure) {
    ServerUnreachable() => Connection.offline,
    ApiError(:final status) when status >= 500 => Connection.serverTrouble,
    ApiError() => Connection.online,
  };

  /// Kegagalan menulis cache tidak boleh menghentikan kasir.
  Future<void> _guardStorage(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      debugPrint('Penyimpanan aman gagal: ${error.runtimeType}');
    }
  }
}
