import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../session/session_controller.dart';
import '../session/session_state.dart';
import 'widgets.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    super.key,
    required this.device,
    required this.session,
    required this.connection,
  });

  final DeviceInfo device;
  final CashierSession session;
  final Connection connection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(sessionControllerProvider.notifier);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            PosHeader(device: device, connection: connection),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          session.cashier.fullName,
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _Detail('Outlet', device.outletName),
                        _Detail('Perangkat', device.deviceName),
                        _Detail(
                          'Cara masuk',
                          session.isOffline ? 'Tanpa internet' : 'Online',
                        ),
                        if (session.isOffline &&
                            connection == Connection.online) ...[
                          const SizedBox(height: 12),
                          const MessageBox(
                            'Koneksi sudah kembali. Ganti kasir dan masuk lagi '
                            'dengan PIN agar sesi ini tercatat di server.',
                            tone: MessageTone.warning,
                          ),
                        ],
                        const SizedBox(height: 12),
                        const MessageBox(
                          'Layar penjualan belum tersedia di versi ini.',
                        ),
                        const SizedBox(height: 24),
                        OutlinedButton(
                          onPressed: controller.switchCashier,
                          child: const Text('Ganti kasir'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 16,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 16))),
      ],
    ),
  );
}
