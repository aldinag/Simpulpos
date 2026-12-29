import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../session/session_controller.dart';
import '../session/session_state.dart';
import 'messages.dart';
import 'widgets.dart';

class CashierScreen extends ConsumerWidget {
  const CashierScreen({super.key, required this.device, required this.state});

  final DeviceInfo device;
  final SessionState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(sessionControllerProvider.notifier);
    final cashiers = state.cashiers;
    final error = state.listError;
    final notice = state.notice;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            PosHeader(
              device: device,
              connection: state.connection,
              trailing: IconButton(
                tooltip: 'Muat ulang',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: state.refreshing ? null : controller.refresh,
                icon: const Icon(Icons.refresh),
              ),
            ),
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                    sliver: SliverList.list(
                      children: [
                        const Text(
                          'Pilih kasir',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (notice != null) ...[
                          const SizedBox(height: 12),
                          MessageBox(noticeMessage(notice)),
                        ],
                        if (cashiers != null && error != null) ...[
                          const SizedBox(height: 12),
                          MessageBox(
                            state.connection == Connection.offline
                                ? 'Tidak ada koneksi ke server. Kasir yang '
                                      'pernah masuk online di tablet ini masih '
                                      'bisa masuk.'
                                : '${listFailureMessage(error)} Daftar '
                                      'terakhir yang tersimpan ditampilkan.',
                            tone: MessageTone.warning,
                          ),
                        ],
                      ],
                    ),
                  ),
                  _content(controller),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(SessionController controller) {
    final cashiers = state.cashiers;
    if (cashiers == null) {
      final error = state.listError;
      if (error == null || state.refreshing) {
        return const SliverFillRemaining(
          hasScrollBody: false,
          child: _Centered(
            title: 'Memuat daftar kasir…',
            child: CircularProgressIndicator(),
          ),
        );
      }
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _Centered(
          title: 'Daftar kasir gagal dimuat',
          detail: listFailureMessage(error),
          child: FilledButton(
            onPressed: controller.refresh,
            child: const Text('Coba lagi'),
          ),
        ),
      );
    }
    if (cashiers.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _Centered(
          title: 'Belum ada kasir di outlet ini',
          detail:
              'Tambahkan kasir dan atur PIN-nya di back office, lalu muat '
              'ulang.',
          child: OutlinedButton(
            onPressed: state.refreshing ? null : controller.refresh,
            child: const Text('Muat ulang'),
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 320,
          mainAxisExtent: 96,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: cashiers.length,
        itemBuilder: (_, index) {
          final cashier = cashiers[index];
          return _CashierTile(
            cashier: cashier,
            needsOnline:
                state.connection == Connection.offline &&
                !state.offlineReady.contains(cashier.id),
            onTap: () => controller.selectCashier(cashier),
          );
        },
      ),
    );
  }
}

class _CashierTile extends StatelessWidget {
  const _CashierTile({
    required this.cashier,
    required this.needsOnline,
    required this.onTap,
  });

  final Cashier cashier;
  final bool needsOnline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: const BorderSide(color: Color(0xFFCBD2D6)),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: Text(
                cashier.fullName,
                maxLines: needsOnline ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (needsOnline)
              const Flexible(
                child: Text(
                  'Harus masuk saat online',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: Color(0xFF704500)),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Centered extends StatelessWidget {
  const _Centered({required this.title, required this.child, this.detail});

  final String title;
  final String? detail;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(
              detail!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
          ],
          const SizedBox(height: 16),
          child,
        ],
      ),
    ),
  );
}
