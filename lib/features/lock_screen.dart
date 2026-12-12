import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../services/secure_files.dart';
import '../state/providers.dart';

/// يطلب البصمة عند فتح التطبيق وعند الرجوع له إذا كان القفل مفعّلًا.
class LockGate extends ConsumerStatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate> with WidgetsBindingObserver {
  bool _unlocked = false;
  bool _busy = false;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryUnlock());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _pausedAt = DateTime.now();
    if (state == AppLifecycleState.resumed && _pausedAt != null) {
      final away = DateTime.now().difference(_pausedAt!);
      if (away > const Duration(minutes: 2) && (ref.read(prefsProvider).valueOrNull?.bioLock ?? false)) {
        setState(() => _unlocked = false);
        _tryUnlock();
      }
    }
  }

  Future<void> _tryUnlock() async {
    final prefs = await ref.read(prefsProvider.future);
    if (!prefs.bioLock) {
      if (mounted) setState(() => _unlocked = true);
      return;
    }
    if (_busy) return;
    _busy = true;
    final ok = await BioAuth.authenticate('افتح مهنيفو');
    _busy = false;
    if (mounted) setState(() => _unlocked = ok);
  }

  @override
  Widget build(BuildContext context) {
    final lockOn = ref.watch(prefsProvider).valueOrNull?.bioLock ?? false;
    if (!lockOn || _unlocked) return widget.child;
    final p = context.pal;
    return Scaffold(
      backgroundColor: p.bgDeep,
      body: SafeArea(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.lock_outline, size: 56, color: p.sub),
            const SizedBox(height: 18),
            const Text('مهنيفو مقفل', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 28),
            IconButton.filled(
              style: IconButton.styleFrom(backgroundColor: AppColors.blue.withAlpha(40), foregroundColor: p.blueSoft),
              iconSize: 40,
              padding: const EdgeInsets.all(20),
              tooltip: 'افتح بالبصمة',
              onPressed: _tryUnlock,
              icon: const Icon(Icons.fingerprint),
            ),
            const SizedBox(height: 10),
            Text('المس للفتح بالبصمة', style: TextStyle(color: p.muted)),
          ]),
        ),
      ),
    );
  }
}
