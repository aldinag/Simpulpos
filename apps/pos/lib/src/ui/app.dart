import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../session/session_controller.dart';
import '../session/session_state.dart';
import 'cashier_screen.dart';
import 'home_screen.dart';
import 'pairing_screen.dart';
import 'pin_screen.dart';
import 'theme.dart';

class SimpulPosApp extends ConsumerStatefulWidget {
  const SimpulPosApp({super.key});

  @override
  ConsumerState<SimpulPosApp> createState() => _SimpulPosAppState();
}

class _SimpulPosAppState extends ConsumerState<SimpulPosApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    final controller = ref.read(sessionControllerProvider.notifier);
    _lifecycle = AppLifecycleListener(
      onHide: () => controller.setActive(false),
      onShow: () => controller.setActive(true),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(sessionControllerProvider);
    return MaterialApp(
      title: 'Simpul POS',
      debugShowCheckedModeBanner: false,
      theme: posTheme(),
      home: _screen(state),
    );
  }

  Widget _screen(SessionState state) {
    if (state.restoring) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(semanticsLabel: 'Memuat'),
        ),
      );
    }
    final device = state.device;
    if (device == null) return PairingScreen(notice: state.notice);
    final session = state.session;
    if (session != null) {
      return HomeScreen(
        device: device,
        session: session,
        connection: state.connection,
      );
    }
    final selected = state.selected;
    if (selected != null) {
      return PinScreen(
        key: ValueKey(selected.id),
        device: device,
        cashier: selected,
        connection: state.connection,
      );
    }
    return CashierScreen(device: device, state: state);
  }
}

/// Ditampilkan saat build memakai alamat server yang tidak boleh dipakai.
class ConfigErrorApp extends StatelessWidget {
  const ConfigErrorApp({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Simpul POS',
    theme: posTheme(),
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Aplikasi belum disiapkan dengan benar',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
