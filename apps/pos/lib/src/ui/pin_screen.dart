import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../session/session_controller.dart';
import '../session/session_state.dart';
import 'messages.dart';
import 'theme.dart';
import 'widgets.dart';

const _minPin = 4;
const _maxPin = 6;

class PinScreen extends ConsumerStatefulWidget {
  const PinScreen({
    super.key,
    required this.device,
    required this.cashier,
    required this.connection,
  });

  final DeviceInfo device;
  final Cashier cashier;
  final Connection connection;

  @override
  ConsumerState<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends ConsumerState<PinScreen> {
  String _pin = '';
  String? _error;
  bool _busy = false;
  Timer? _countdown;

  SessionController get _controller =>
      ref.read(sessionControllerProvider.notifier);

  Duration get _lock => _controller.lockRemaining(widget.cashier.id);

  @override
  void initState() {
    super.initState();
    if (_lock > Duration.zero) _startCountdown();
  }

  @override
  void dispose() {
    _countdown?.cancel();
    super.dispose();
  }

  void _startCountdown() {
    _countdown?.cancel();
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_lock == Duration.zero) timer.cancel();
      setState(() {});
    });
  }

  void _press(String digit) {
    if (_pin.length == _maxPin) return;
    setState(() {
      _pin += digit;
      _error = null;
    });
  }

  void _erase() =>
      setState(() => _pin = _pin.substring(0, max(0, _pin.length - 1)));

  Future<void> _submit() async {
    final pin = _pin;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await _controller.submitPin(pin);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _pin = '';
      _error = switch (result) {
        PinAccepted() || PinCancelled() || PinLocked() => null,
        PinWrong() => wrongPinMessage(result),
        PinOfflineDenied() => offlineDeniedMessage(result),
        PinServerError(:final error) => serverErrorMessage(error),
        PinStorageError() =>
          'Penyimpanan tablet bermasalah. Masuk saat online, atau mulai ulang '
              'tablet.',
      };
    });
    if (result is PinLocked) _startCountdown();
  }

  @override
  Widget build(BuildContext context) {
    final lock = _lock;
    final locked = lock > Duration.zero;
    final message = locked
        ? 'Terlalu banyak percobaan. Coba lagi dalam ${formatWait(lock)}.'
        : _error;
    final enabled = !_busy && !locked;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) => _controller.backToCashiers(),
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              PosHeader(device: widget.device, connection: widget.connection),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 600;
                    final info = _Info(
                      cashier: widget.cashier,
                      length: _pin.length,
                      busy: _busy,
                      message: message,
                      onBack: _controller.backToCashiers,
                    );
                    // Di layar pendek tombol mengecil, tetapi tidak di bawah
                    // 56dp. Selebihnya layar bisa digulir.
                    final keyHeight = wide
                        ? ((constraints.maxHeight - 32 - 3 * _Keypad.gap) / 4)
                              .clamp(56.0, 88.0)
                        : 68.0;
                    final keypad = _Keypad(
                      keyHeight: keyHeight,
                      onDigit: enabled && _pin.length < _maxPin ? _press : null,
                      onErase: enabled && _pin.isNotEmpty ? _erase : null,
                      onSubmit: enabled && _pin.length >= _minPin
                          ? _submit
                          : null,
                    );
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: max(0, constraints.maxHeight - 32),
                        ),
                        child: Center(
                          child: wide
                              ? ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 880,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(child: info),
                                      const SizedBox(width: 32),
                                      Expanded(child: keypad),
                                    ],
                                  ),
                                )
                              : ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 400,
                                  ),
                                  child: Column(
                                    children: [
                                      info,
                                      const SizedBox(height: 24),
                                      keypad,
                                    ],
                                  ),
                                ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({
    required this.cashier,
    required this.length,
    required this.busy,
    required this.message,
    required this.onBack,
  });

  final Cashier cashier;
  final int length;
  final bool busy;
  final String? message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back),
          label: const Text('Pilih kasir lain'),
        ),
        const SizedBox(height: 8),
        Text(
          cashier.fullName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          busy ? 'Memeriksa PIN…' : 'Masukkan PIN 4–6 digit',
          style: const TextStyle(fontSize: 16),
        ),
        const SizedBox(height: 16),
        Semantics(
          label: '$length digit dimasukkan',
          child: Row(
            children: [
              for (var i = 0; i < _maxPin; i++)
                Container(
                  width: 18,
                  height: 18,
                  margin: const EdgeInsets.only(right: 14),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < length ? scheme.primary : Colors.white,
                    border: Border.all(
                      width: 2,
                      color: i < length
                          ? scheme.primary
                          : const Color(0xFF78868D),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (message != null) ...[
          const SizedBox(height: 16),
          MessageBox(message!, tone: MessageTone.error),
        ],
      ],
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.keyHeight,
    required this.onDigit,
    required this.onErase,
    required this.onSubmit,
  });

  static const gap = 8.0;

  final double keyHeight;
  final void Function(String)? onDigit;
  final VoidCallback? onErase;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    final onDigit = this.onDigit;
    Widget digit(String value) => _Key(
      label: value,
      height: keyHeight,
      onPressed: onDigit == null ? null : () => onDigit(value),
    );
    final rows = [
      [digit('1'), digit('2'), digit('3')],
      [digit('4'), digit('5'), digit('6')],
      [digit('7'), digit('8'), digit('9')],
      [
        _Key(label: 'Hapus', height: keyHeight, onPressed: onErase),
        digit('0'),
        _Key(
          label: 'Masuk',
          height: keyHeight,
          onPressed: onSubmit,
          primary: true,
        ),
      ],
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, row) in rows.indexed)
          Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : gap),
            child: Row(
              children: [
                for (final (column, key) in row.indexed) ...[
                  if (column > 0) const SizedBox(width: gap),
                  Expanded(child: key),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({
    required this.label,
    required this.height,
    required this.onPressed,
    this.primary = false,
  });

  final String label;
  final double height;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final child = FittedBox(
      child: Text(
        label,
        style: TextStyle(
          fontSize: label.length == 1 ? 28 : 18,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    final size = Size(minTouchTarget, height);
    const padding = EdgeInsets.symmetric(horizontal: 8);
    return SizedBox(
      height: height,
      child: primary
          ? FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                minimumSize: size,
                padding: padding,
              ),
              child: child,
            )
          : OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                minimumSize: size,
                padding: padding,
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1C2529),
              ),
              child: child,
            ),
    );
  }
}
