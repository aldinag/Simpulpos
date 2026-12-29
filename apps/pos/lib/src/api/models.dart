/// Bentuk data dari `packages/contracts/openapi.yaml` yang dipakai kasir.
library;

typedef Json = Map<String, dynamic>;

class Cashier {
  const Cashier({
    required this.id,
    required this.fullName,
    required this.pinVersion,
  });

  factory Cashier.fromJson(Json json) => Cashier(
    id: json['id'] as String,
    fullName: json['full_name'] as String,
    pinVersion: json['pin_version'] as String,
  );

  final String id;
  final String fullName;

  /// Berubah setiap PIN diatur ulang di server.
  final String pinVersion;

  Json toJson() => {'id': id, 'full_name': fullName, 'pin_version': pinVersion};
}

/// Identitas tablet ini. Nama bisnis hanya dikirim saat pairing.
class DeviceInfo {
  const DeviceInfo({
    required this.deviceName,
    required this.outletName,
    required this.businessName,
  });

  factory DeviceInfo.fromJson(Json json) => DeviceInfo(
    deviceName: json['device_name'] as String,
    outletName: json['outlet_name'] as String,
    businessName: json['business_name'] as String,
  );

  final String deviceName;
  final String outletName;
  final String businessName;

  Json toJson() => {
    'device_name': deviceName,
    'outlet_name': outletName,
    'business_name': businessName,
  };
}

class RegisteredDevice {
  const RegisteredDevice({required this.token, required this.info});

  factory RegisteredDevice.fromJson(Json json) => RegisteredDevice(
    token: json['device_token'] as String,
    info: DeviceInfo(
      deviceName: (json['device'] as Json)['name'] as String,
      outletName: (json['outlet'] as Json)['name'] as String,
      businessName: (json['tenant'] as Json)['name'] as String,
    ),
  );

  final String token;
  final DeviceInfo info;
}

class DeviceCashiers {
  const DeviceCashiers({
    required this.deviceName,
    required this.outletName,
    required this.cashiers,
  });

  factory DeviceCashiers.fromJson(Json json) => DeviceCashiers(
    deviceName: (json['device'] as Json)['name'] as String,
    outletName: (json['outlet'] as Json)['name'] as String,
    cashiers: [
      for (final item in json['cashiers'] as List)
        Cashier.fromJson(item as Json),
    ],
  );

  final String deviceName;
  final String outletName;
  final List<Cashier> cashiers;
}

class CashierLogin {
  const CashierLogin({
    required this.accessToken,
    required this.expiresIn,
    required this.cashier,
    required this.permissions,
  });

  factory CashierLogin.fromJson(Json json) => CashierLogin(
    accessToken: json['access_token'] as String,
    expiresIn: Duration(seconds: json['expires_in'] as int),
    cashier: Cashier.fromJson(json['user'] as Json),
    permissions: [...(json['permissions'] as List).cast<String>()],
  );

  final String accessToken;
  final Duration expiresIn;
  final Cashier cashier;
  final List<String> permissions;
}
