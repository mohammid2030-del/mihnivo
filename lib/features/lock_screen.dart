import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../services/privacy.dart';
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
  bool _covered = false; // غطاء يخفي المحتوى في شاشة التطبيقات الحديثة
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
    final privacy = ref.read(prefsProvider).valueOrNull?.privacyPreview ?? true;
    if (privacy) {
      final cover = state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
      if (cover != _covered) setState(() => _covered = cover);
    }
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
    PrivacyGuard.setSecure(prefs.privacyPreview);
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

  Widget _cover(BuildContext context) {
    final p = context.pal;
    return ColoredBox(
      color: p.bgDeep,
      child: Center(child: Icon(Icons.lock_outline, size: 48, color: p.sub)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(prefsProvider).valueOrNull;
    ref.listen(prefsProvider.select((v) => v.valueOrNull?.privacyPreview), (_, on) {
      if (on != null) PrivacyGuard.setSecure(on);
    });
    final lockOn = prefs?.bioLock ?? false;
    if (!lockOn || _unlocked) {
      return Stack(children: [widget.child, if (_covered) Positioned.fill(child: _cover(context))]);
    }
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
