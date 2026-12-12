import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as pth;

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/extra_models.dart';
import '../../services/secure_files.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';

class VaultScreen extends ConsumerStatefulWidget {
  const VaultScreen({super.key});
  @override
  ConsumerState<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends ConsumerState<VaultScreen> with WidgetsBindingObserver {
  /// تُقفل الخزنة بعد هذه المدة دون لمس، أو إذا بقي التطبيق في الخلفية أطول منها.
  static const autoLockAfter = Duration(minutes: 2);
  bool _locked = true;
  Timer? _idle;
  DateTime? _bgAt;
  int? _folder; // تصفية حسب المجلد
  bool _busy = false;

  static const _icons = [Icons.description_outlined, Icons.receipt_long_outlined, Icons.workspace_premium_outlined, Icons.folder_outlined];
  static const _colors = [AppColors.blue, AppColors.green, AppColors.amber, Color(0xFFC9CED6)];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _idle?.cancel();
    SecureFiles.instance.clearTemp();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_locked) return;
    if (state == AppLifecycleState.paused) {
      _bgAt = DateTime.now();
      _idle?.cancel(); // لا نحذف الملف المؤقت وهو مفتوح في عارض خارجي
    } else if (state == AppLifecycleState.resumed) {
      final away = _bgAt == null ? Duration.zero : DateTime.now().difference(_bgAt!);
      _bgAt = null;
      if (away > autoLockAfter) {
        _lock();
      } else {
        _touch();
      }
    }
  }

  void _touch() {
    if (_locked) return;
    _idle?.cancel();
    _idle = Timer(autoLockAfter, _lock);
  }

  Future<void> _unlock() async {
    final ok = await BioAuth.authenticate('افتح الخزنة الآمنة');
    if (ok && mounted) {
      setState(() => _locked = false);
      _touch();
      try {
        await SecureFiles.instance.migrateLegacy(); // ترقية الملفات القديمة إلى AES-GCM
      } catch (_) {}
    }
  }

  Future<void> _lock() async {
    _idle?.cancel();
    await SecureFiles.instance.clearTemp();
    if (mounted) setState(() => _locked = true);
  }

  Future<void> _add() async {
    final folder = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('أين تحفظ المستند؟'),
        children: [
          for (var i = 0; i < vaultFolders.length; i++)
            SimpleDialogOption(onPressed: () => Navigator.pop(ctx, i), child: Text(vaultFolders[i])),
        ],
      ),
    );
    if (folder == null) return;
    final res = await FilePicker.platform.pickFiles(withData: true);
    final f = res?.files.single;
    if (f == null) return;
    setState(() => _busy = true);
    try {
      final bytes = f.bytes ?? await File(f.path!).readAsBytes();
      final id = DateTime.now().microsecondsSinceEpoch.toString();
      await SecureFiles.instance.store(id, bytes);
      final idx = ref.read(vaultProvider.notifier);
      final ext = pth.extension(f.name).replaceFirst('.', '').toUpperCase();
      await idx.save(VaultIndex([
        VaultDoc(id: id, name: f.name, folder: folder, ext: ext.isEmpty ? 'FILE' : ext, size: bytes.length, added: DateTime.now()),
        ...idx.current.docs,
      ]));
      if (mounted) toast(context, 'حُفظ المستند مشفّرًا');
    } catch (_) {
      if (mounted) toast(context, 'تعذّر حفظ المستند');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(VaultDoc d) async {
    try {
      final f = await SecureFiles.instance.openTemp(d.id, d.name);
      await OpenFilex.open(f.path);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر فتح المستند');
    }
  }

  Future<void> _delete(VaultDoc d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المستند؟'),
        content: Text(d.name),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    await SecureFiles.instance.delete(d.id);
    final idx = ref.read(vaultProvider.notifier);
    await idx.save(VaultIndex(idx.current.docs.where((x) => x.id != d.id).toList()));
  }

  String _size(int b) => b > 1024 * 1024 ? '${(b / 1024 / 1024).toStringAsFixed(1)} م.ب' : '${(b / 1024).ceil()} ك.ب';

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (_locked) {
      return Scaffold(
        backgroundColor: p.dark ? const Color(0xFF070F22) : p.bg,
        body: GlowBackground(
          color: const Color(0xFFC9CED6),
          top: 120,
          left: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 16, 28, 40),
              child: Column(children: [
                const Align(alignment: AlignmentDirectional.centerStart, child: ScreenHeader(title: '')),
                const Spacer(),
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(36), border: Border.all(color: p.border)),
                  child: Icon(Icons.lock_outline_rounded, size: 56, color: p.sub),
                ),
                const SizedBox(height: 28),
                const Text('الخزنة الآمنة', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Text('عقودك ومسيرات رواتبك وشهاداتك، مشفّرة ومحفوظة على جهازك فقط.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.7, color: p.sub)),
                const Spacer(flex: 2),
                Semantics(
                  button: true,
                  label: 'افتح الخزنة بالبصمة',
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _unlock,
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.blue.withAlpha(36),
                        border: Border.all(color: AppColors.blue.withAlpha(128)),
                      ),
                      child: Icon(Icons.fingerprint, size: 44, color: p.blueSoft),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text('المس للفتح بالبصمة', style: TextStyle(fontSize: 13, color: p.muted)),
              ]),
            ),
          ),
        ),
      );
    }

    final docs = ref.watch(vaultProvider).valueOrNull?.docs ?? const <VaultDoc>[];
    final shown = _folder == null ? docs : docs.where((d) => d.folder == _folder).toList();

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _touch(),
      child: _unlockedView(context, p, docs, shown),
    );
  }

  Widget _unlockedView(BuildContext context, Palette p, List<VaultDoc> docs, List<VaultDoc> shown) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            ScreenHeader(
              title: 'الخزنة',
              trailing: SquareButton(icon: Icons.lock_outline, label: 'قفل الخزنة', onTap: _lock),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.green.withAlpha(26),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.green.withAlpha(64)),
              ),
              child: Row(children: [
                Icon(Icons.verified_user_outlined, size: 16, color: p.greenSoft),
                const SizedBox(width: 8),
                Text('مشفّرة على جهازك (AES-256-GCM) · تُقفل تلقائيًا بعد دقيقتين', style: TextStyle(fontSize: 12, color: p.greenSoft)),
              ]),
            ),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.45,
              children: [
                for (var i = 0; i < vaultFolders.length; i++)
                  GlassCard(
                    radius: 20,
                    padding: const EdgeInsets.all(14),
                    borderColor: _folder == i ? AppColors.blue : null,
                    onTap: () => setState(() => _folder = _folder == i ? null : i),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(color: _colors[i].withAlpha(36), borderRadius: BorderRadius.circular(12)),
                        child: Icon(_icons[i], size: 20, color: _colors[i]),
                      ),
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(vaultFolders[i], style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        Text('${docs.where((d) => d.folder == i).length} ملف', style: TextStyle(fontSize: 12, color: p.muted)),
                      ]),
                    ]),
                  ),
              ],
            ),
            SectionLabel(_folder == null ? 'أُضيف مؤخرًا' : vaultFolders[_folder!]),
            if (shown.isEmpty)
              GlassCard(child: Text('لا توجد مستندات بعد.', style: TextStyle(color: p.muted)))
            else
              CardList(children: [
                for (var i = 0; i < shown.length; i++)
                  InkWell(
                    onTap: () => _open(shown[i]),
                    onLongPress: () => _delete(shown[i]),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 58),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(border: i == shown.length - 1 ? null : Border(bottom: BorderSide(color: p.divider))),
                      child: Row(children: [
                        Container(
                          width: 38,
                          height: 38,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.border)),
                          child: Text(shown[i].ext.length > 4 ? shown[i].ext.substring(0, 4) : shown[i].ext,
                              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: p.sub)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(shown[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
                            Text('${dayMonth(shown[i].added)} · ${_size(shown[i].size)}', style: TextStyle(fontSize: 11, color: p.muted)),
                          ]),
                        ),
                      ]),
                    ),
                  ),
              ]),
            const SizedBox(height: 6),
            Text('اضغط لفتح المستند، واضغط مطولًا لحذفه.', style: TextStyle(fontSize: 11, color: p.muted)),
            const SizedBox(height: 14),
            FilledButton(onPressed: _busy ? null : _add, child: Text(_busy ? 'جارٍ التشفير...' : 'إضافة مستند')),
          ],
        ),
      ),
    );
  }
}
