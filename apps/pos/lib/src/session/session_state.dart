import '../api/models.dart';
import '../api/pos_api.dart';
import '../offline/offline_vault.dart';

enum Connection {
  checking,
  online,
  offline,

  /// Server terjangkau, tetapi menjawab dengan error 5xx.
  serverTrouble,
}

/// Alasan kasir dipindahkan ke layar lain tanpa memintanya.
enum SessionNotice { deviceRevoked, sessionEnded, cashierRemoved }

class CashierSession {
  const CashierSession({
    required this.cashier,
    required this.permissions,
    required this.expiresAt,
    this.accessToken,
  });

  final Cashier cashier;
  final List<String> permissions;
  final DateTime expiresAt;

  /// Hanya di memori. Null jika kasir masuk tanpa internet.
  final String? accessToken;

  bool get isOffline => accessToken == null;
}

class SessionState {
  const SessionState({
    this.restoring = true,
    this.device,
    this.cashiers,
    this.offlineReady = const {},
    this.refreshing = false,
    this.listError,
    this.connection = Connection.checking,
    this.selected,
    this.session,
    this.notice,
  });

  /// Penyimpanan belum selesai dibaca.
  final bool restoring;

  /// Null jika tablet belum terhubung ke bisnis.
  final DeviceInfo? device;

  /// Null jika daftarnya belum pernah dimuat.
  final List<Cashier>? cashiers;

  /// Kasir yang bisa masuk tanpa internet.
  final Set<String> offlineReady;
  final bool refreshing;
  final ApiFailure? listError;
  final Connection connection;
  final Cashier? selected;
  final CashierSession? session;
  final SessionNotice? notice;

  SessionState copyWith({
    bool? restoring,
    DeviceInfo? device,
    List<Cashier>? cashiers,
    Set<String>? offlineReady,
    bool? refreshing,
    ApiFailure? Function()? listError,
    Connection? connection,
    Cashier? Function()? selected,
    CashierSession? Function()? session,
    SessionNotice? Function()? notice,
  }) => SessionState(
    restoring: restoring ?? this.restoring,
    device: device ?? this.device,
    cashiers: cashiers ?? this.cashiers,
    offlineReady: offlineReady ?? this.offlineReady,
    refreshing: refreshing ?? this.refreshing,
    listError: listError == null ? this.listError : listError(),
    connection: connection ?? this.connection,
    selected: selected == null ? this.selected : selected(),
    session: session == null ? this.session : session(),
    notice: notice == null ? this.notice : notice(),
  );
}

sealed class PairResult {
  const PairResult();
}

class PairSucceeded extends PairResult {
  const PairSucceeded();
}

class PairFailed extends PairResult {
  const PairFailed(this.failure);
  final ApiFailure failure;
}

/// Server sudah menerima kode, tetapi token tidak bisa disimpan.
class PairNotSaved extends PairResult {
  const PairNotSaved();
}

sealed class PinResult {
  const PinResult();
}

class PinAccepted extends PinResult {
  const PinAccepted();
}

class PinWrong extends PinResult {
  const PinWrong({this.offlineAttemptsLeft});

  /// Null jika server yang menolak.
  final int? offlineAttemptsLeft;
}

class PinLocked extends PinResult {
  const PinLocked(this.retryAfter);
  final Duration retryAfter;
}

class PinOfflineDenied extends PinResult {
  const PinOfflineDenied(this.reason, {required this.serverTrouble});
  final OfflineDenial reason;

  /// True jika server menjawab 502, 503, atau 504, bukan karena internet mati.
  final bool serverTrouble;
}

class PinServerError extends PinResult {
  const PinServerError(this.error);
  final ApiError error;
}

class PinStorageError extends PinResult {
  const PinStorageError();
}

/// Layar sudah berpindah, jadi tidak ada yang perlu ditampilkan.
class PinCancelled extends PinResult {
  const PinCancelled();
}
