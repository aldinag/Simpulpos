import '../api/pos_api.dart';
import '../offline/offline_vault.dart';
import '../session/session_state.dart';

String formatWait(Duration wait) {
  final seconds = (wait.inMilliseconds / 1000).ceil();
  final minutes = seconds ~/ 60;
  final rest = seconds % 60;
  return minutes == 0
      ? '$rest detik'
      : '$minutes menit ${rest.toString().padLeft(2, '0')} detik';
}

String pairFailureMessage(ApiFailure failure) => switch (failure) {
  ServerUnreachable() =>
    'Tidak bisa terhubung ke server. Periksa koneksi internet, lalu coba lagi.',
  ApiError(code: 'PAIRING_CODE_INVALID') || ApiError(status: 400) =>
    'Kode salah, sudah dipakai, atau kedaluwarsa. Buat kode baru di back '
        'office, menu Perangkat.',
  ApiError(status: 429, :final retryAfter) =>
    retryAfter == null
        ? 'Terlalu banyak percobaan. Tunggu beberapa menit, lalu coba lagi.'
        : 'Terlalu banyak percobaan. Coba lagi dalam '
              '${formatWait(retryAfter)}.',
  ApiError() => serverErrorMessage(failure),
};

String serverErrorMessage(ApiError error) => error.status >= 500
    ? 'Server sedang bermasalah. Coba lagi sebentar lagi.'
    : 'Permintaan ditolak server (${error.status} ${error.code}). Coba lagi, '
          'atau hubungi pemilik usaha jika tetap gagal.';

String listFailureMessage(ApiFailure failure) => switch (failure) {
  ServerUnreachable() =>
    'Tidak bisa terhubung ke server. Periksa koneksi internet, lalu coba lagi.',
  ApiError(status: 429) =>
    'Terlalu banyak permintaan. Coba lagi sebentar lagi.',
  ApiError() => serverErrorMessage(failure),
};

String offlineDeniedMessage(PinOfflineDenied result) {
  final cause = result.serverTrouble
      ? 'Server sedang bermasalah'
      : 'Tidak ada koneksi ke server';
  return switch (result.reason) {
    OfflineDenial.notEnrolled =>
      '$cause. Kasir ini harus masuk saat online dulu di tablet ini.',
    OfflineDenial.expired =>
      '$cause. Login online terakhir sudah lebih dari '
          '${offlineWindow.inDays} hari, jadi kasir ini harus masuk saat '
          'online.',
    OfflineDenial.tooManyFailures =>
      '$cause. PIN sudah $maxOfflineFailures kali salah, jadi kasir ini harus '
          'masuk saat online.',
    OfflineDenial.clockMovedBack =>
      '$cause, dan jam tablet mundur dari waktu terakhir. Betulkan tanggal '
          'dan jam tablet, atau masuk saat online.',
  };
}

String wrongPinMessage(PinWrong result) => switch (result.offlineAttemptsLeft) {
  null => 'PIN salah. Coba lagi.',
  0 => 'PIN salah. Kasir ini harus masuk saat online.',
  final left => 'PIN salah. Sisa $left percobaan tanpa internet.',
};

String noticeMessage(SessionNotice notice) => switch (notice) {
  SessionNotice.deviceRevoked =>
    'Tablet ini sudah dicabut dari back office, jadi datanya dihapus. '
        'Masukkan kode pairing baru untuk memakainya lagi.',
  SessionNotice.sessionEnded =>
    'Sesi kasir sudah berakhir. Pilih kasir untuk masuk lagi.',
  SessionNotice.cashierRemoved =>
    'Kasir tersebut tidak lagi terdaftar di outlet ini.',
};

String connectionLabel(Connection connection) => switch (connection) {
  Connection.checking => 'Memeriksa koneksi',
  Connection.online => 'Online',
  Connection.offline => 'Offline',
  Connection.serverTrouble => 'Server bermasalah',
};
