import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../session/session_controller.dart';
import '../session/session_state.dart';
import 'messages.dart';
import 'widgets.dart';

const pairingCodeLength = 8;

/// Huruf kecil, spasi, dan tanda hubung tidak berpengaruh.
String normalizePairingCode(String input) =>
    input.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

class PairingScreen extends ConsumerStatefulWidget {
  const PairingScreen({super.key, this.notice});

  final SessionNotice? notice;

  @override
  ConsumerState<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends ConsumerState<PairingScreen> {
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final code = normalizePairingCode(_code.text);
    if (code.length != pairingCodeLength) {
      setState(() => _error = 'Kode pairing terdiri dari 8 karakter.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(sessionControllerProvider.notifier)
        .pair(code);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = switch (result) {
        PairSucceeded() => null,
        PairFailed(:final failure) => pairFailureMessage(failure),
        PairNotSaved() =>
          'Data tidak bisa disimpan dengan aman di tablet ini. Mulai ulang '
              'tablet, lalu pakai kode pairing baru.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final notice = widget.notice;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Hubungkan tablet',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Buka back office, pilih menu Perangkat, lalu buat kode '
                    'pairing. Kode berlaku 10 menit.',
                    style: TextStyle(fontSize: 16),
                  ),
                  if (notice != null) ...[
                    const SizedBox(height: 16),
                    MessageBox(
                      noticeMessage(notice),
                      tone: MessageTone.warning,
                    ),
                  ],
                  const SizedBox(height: 24),
                  TextField(
                    controller: _code,
                    enabled: !_busy,
                    autocorrect: false,
                    enableSuggestions: false,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[A-Za-z0-9\s-]'),
                      ),
                      LengthLimitingTextInputFormatter(20),
                    ],
                    onSubmitted: (_) => _submit(),
                    style: const TextStyle(fontSize: 24, letterSpacing: 3),
                    decoration: const InputDecoration(
                      labelText: 'Kode pairing',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    MessageBox(_error!, tone: MessageTone.error),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(_busy ? 'Menghubungkan…' : 'Hubungkan'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
