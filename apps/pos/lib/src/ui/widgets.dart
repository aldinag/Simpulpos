import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../session/session_state.dart';
import 'messages.dart';

/// Kepala layar: outlet dan perangkat di kiri, status koneksi selalu di kanan.
class PosHeader extends StatelessWidget {
  const PosHeader({
    super.key,
    required this.device,
    required this.connection,
    this.trailing,
  });

  final DeviceInfo device;
  final Connection connection;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Material(
      color: Colors.white,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFDDE1E4))),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    device.outletName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${device.businessName} · ${device.deviceName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ConnectionBadge(connection),
            if (trailing != null) ...[const SizedBox(width: 4), trailing!],
          ],
        ),
      ),
    );
  }
}

class ConnectionBadge extends StatelessWidget {
  const ConnectionBadge(this.connection, {super.key});

  final Connection connection;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (connection) {
      Connection.checking => (const Color(0xFFECEFF1), const Color(0xFF37474F)),
      Connection.online => (const Color(0xFFE3F4EA), const Color(0xFF14603A)),
      Connection.offline => (const Color(0xFFFFF1CC), const Color(0xFF704500)),
      Connection.serverTrouble => (
        const Color(0xFFFDE8E6),
        const Color(0xFF9B1C12),
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          connectionLabel(connection),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: foreground,
          ),
        ),
      ),
    );
  }
}

enum MessageTone { info, warning, error }

class MessageBox extends StatelessWidget {
  const MessageBox(this.message, {super.key, this.tone = MessageTone.info});

  final String message;
  final MessageTone tone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      MessageTone.info => (const Color(0xFFECEFF1), const Color(0xFF263238)),
      MessageTone.warning => (const Color(0xFFFFF1CC), const Color(0xFF704500)),
      MessageTone.error => (const Color(0xFFFDE8E6), const Color(0xFF9B1C12)),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(message, style: TextStyle(fontSize: 15, color: foreground)),
      ),
    );
  }
}
