import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as pth;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/country.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../services/events_service.dart';
import '../../services/notifications.dart';
import '../../services/secure_files.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../home/home_customize_screen.dart';
import 'privacy_screen.dart';
import '../onboarding/setup_screen.dart';
import '../paywall/paywall_screen.dart';
import '../salary/salary_setup_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  void _go(BuildContext context, Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  Future<void> _pickCountry(BuildContext context, WidgetRef ref, Prefs prefs) async {
    final code = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text('دولة العمل', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('تتغير معها العملة، وحقوقي، والعطل الرسمية، والفعاليات، وطريقة حساب العمل الإضافي والاشتراكات.',
                style: TextStyle(fontSize: 12, color: ctx.pal.muted, height: 1.5)),
          ),
          for (final c in countries)
            ListTile(
              title: Text(c.name),
              subtitle: Text('${c.lawLabel} · ${c.currencyName}', style: const TextStyle(fontSize: 12)),
              trailing: c.code == prefs.country ? const Icon(Icons.check, color: AppColors.blue) : null,
              onTap: () => Navigator.pop(ctx, c.code),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (code == null || code == prefs.country) return;
    await changeCountry(ref, code);
    await ref.read(eventsPrefsProvider.notifier).resetForCountry();
    if (!context.mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Future<String?> _askPassword(BuildContext context, String title) async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, obscureText: true, autofocus: true, decoration: const InputDecoration(hintText: 'كلمة مرور النسخة')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('متابعة')),
        ],
      ),
    );
    c.dispose();
    return v == null || v.isEmpty ? null : v;
  }

  Future<void> _backup(BuildContext context, WidgetRef ref) async {
    final pass = await _askPassword(context, 'نسخة احتياطية مشفّرة');
    if (pass == null) return;
    final db = await ref.read(databaseProvider.future);
    final bytes = SecureFiles.encryptWithPassword(pass, await db.exportAll());
    final now = DateTime.now();
    final f = File(pth.join((await getTemporaryDirectory()).path, 'mihnivo-backup-${now.year}${two(now.month)}${two(now.day)}.mhv'));
    await f.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles([XFile(f.path)], text: 'نسخة مهنيفو الاحتياطية');
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final res = await FilePicker.platform.pickFiles(withData: true);
    final f = res?.files.single;
    if (f == null || !context.mounted) return;
    final pass = await _askPassword(context, 'كلمة مرور النسخة');
    if (pass == null) return;
    try {
      final Uint8List data = f.bytes ?? await File(f.path!).readAsBytes();
      final json = SecureFiles.decryptWithPassword(pass, data);
      final db = await ref.read(databaseProvider.future);
      await db.importAll(json);
      ref.invalidate(databaseProvider);
      if (context.mounted) toast(context, 'تمت الاستعادة');
    } catch (_) {
      if (context.mounted) toast(context, 'كلمة المرور غير صحيحة أو الملف تالف');
    }
  }

  Future<void> _exportCsv(WidgetRef ref) async {
    final db = await ref.read(databaseProvider.future);
    final rows = await db.allAttendance();
    final b = StringBuffer('﻿التاريخ,الحضور,الانصراف,الساعات\n');
    for (final r in rows) {
      b.writeln('${r.checkIn.year}-${two(r.checkIn.month)}-${two(r.checkIn.day)},'
          '${timeLabel(r.checkIn)},${r.checkOut == null ? '' : timeLabel(r.checkOut!)},'
          '${r.checkOut == null ? '' : hoursLabel(r.checkOut!.difference(r.checkIn))}');
    }
    final f = File(pth.join((await getTemporaryDirectory()).path, 'mihnivo-attendance.csv'));
    await f.writeAsString(b.toString(), flush: true);
    await Share.shareXFiles([XFile(f.path)], text: 'سجل الحضور من مهنيفو');
  }

  Future<void> _confirmWipe(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف جميع البيانات؟'),
        content: const Text('سيُحذف ملف قاعدة البيانات ومستندات الخزنة ومفاتيح تشفيرها والتذكيرات المجدولة من هذا الجهاز. لا يمكن التراجع، ولن تبقى إلا النسخ الاحتياطية التي صدّرتها بنفسك.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text('حذف', style: TextStyle(color: c.pal.red))),
        ],
      ),
    );
    if (ok != true) return;
    await NotificationService.instance.cancelAll();
    await SecureFiles.instance.wipe();
    await ref.read(profileProvider.notifier).wipeAll();
    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Future<void> _toggleBio(BuildContext context, WidgetRef ref, Prefs prefs, bool v) async {
    if (v) {
      if (!await BioAuth.available()) {
        if (context.mounted) toast(context, 'جهازك لا يدعم القفل بالبصمة أو الرمز');
        return;
      }
      if (!await BioAuth.authenticate('فعّل القفل بالبصمة')) return;
    }
    await ref.read(prefsProvider.notifier).save(prefs.copyWith(bioLock: v));
  }

  Future<void> _toggleJournal(BuildContext context, WidgetRef ref, Prefs prefs, bool v) async {
    if (v && !await BioAuth.available()) {
      if (context.mounted) toast(context, 'جهازك لا يدعم القفل بالبصمة أو الرمز');
      return;
    }
    if (!await BioAuth.authenticate(v ? 'فعّل قفل اليوميات' : 'أوقف قفل اليوميات')) return;
    await ref.read(prefsProvider.notifier).save(prefs.copyWith(journalLock: v));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final profile = ref.watch(profileProvider).valueOrNull;
    final prefs = ref.watch(prefsProvider).valueOrNull ?? const Prefs();
    final salary = ref.watch(salaryProvider).valueOrNull?.config;
    final pn = ref.read(prefsProvider.notifier);
    final name = profile?.name ?? '';

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const ScreenHeader(title: 'الإعدادات'),
            const SizedBox(height: 14),
            GlassCard(
              radius: 22,
              child: Column(children: [
                Row(children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: AppColors.blue.withAlpha(46),
                    child: Text(name.isEmpty ? 'م' : name.characters.first,
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: p.blueSoft)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name.isEmpty ? 'بدون اسم' : name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      Text('باقة مجانية · بدون حساب، بياناتك على جهازك', style: TextStyle(fontSize: 12, color: p.muted)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: () => _go(context, const PaywallScreen()),
                  icon: const Icon(Icons.star_rounded, size: 18),
                  label: const Text('ترقية إلى Plus أو Pro'),
                ),
              ]),
            ),
            const SectionLabel('العمل'),
            CardList(children: [
              ListRow(icon: Icons.work_outline, label: 'وظائفي', value: 'وظيفة واحدة', onTap: () => _go(context, const SetupScreen(editing: true))),
              ListRow(
                icon: Icons.calendar_month_outlined,
                label: 'أنماط الدوام',
                value: profile?.pattern?.summary.split(' · ').first,
                onTap: () => _go(context, const SetupScreen(editing: true)),
              ),
              ListRow(
                icon: Icons.account_balance_wallet_outlined,
                label: 'الراتب والبدلات',
                value: salary == null ? 'غير مُدخل' : 'يُصرف يوم ${salary.payday}',
                onTap: () => _go(context, const SalarySetupScreen()),
              ),
              ListRow(icon: Icons.public, label: 'دولة العمل', value: prefs.countryInfo.name, last: true, onTap: () => _pickCountry(context, ref, prefs)),
            ]),
            const SectionLabel('المظهر واللغة'),
            GlassCard(
              radius: 20,
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                Segmented(
                  labels: const ['ليلي', 'نهاري', 'تلقائي'],
                  index: prefs.themeMode,
                  onChanged: (i) => pn.save(prefs.copyWith(themeMode: i)),
                ),
                const SizedBox(height: 6),
                const ListRow(label: 'اللغة', value: 'العربية'),
                ListRow(label: 'العملة', value: prefs.countryInfo.currencyName),
              ListRow(label: 'تخصيص الرئيسية', last: true, onTap: () => _go(context, const HomeCustomizeScreen())),
              ]),
            ),
            const SectionLabel('الخصوصية والأمان'),
            CardList(children: [
              ListRow(label: 'سياسة الخصوصية', icon: Icons.privacy_tip_outlined, onTap: () => _go(context, const PrivacyScreen())),
              ListRow(
                label: 'القفل بالبصمة',
                trailing: AppSwitch(label: 'القفل بالبصمة', value: prefs.bioLock, onChanged: (v) => _toggleBio(context, ref, prefs, v)),
              ),
              ListRow(
                label: 'قفل اليوميات بالبصمة',
                trailing: AppSwitch(label: 'قفل اليوميات', value: prefs.journalLock, onChanged: (v) => _toggleJournal(context, ref, prefs, v)),
              ),
              ListRow(
                label: 'وضع الخصوصية (إخفاء المبالغ)',
                trailing: AppSwitch(label: 'إخفاء المبالغ', value: prefs.hideHome, onChanged: (v) => pn.save(prefs.copyWith(hideHome: v))),
              ),
              ListRow(
                label: 'إخفاء المحتوى في التطبيقات الحديثة',
                trailing: AppSwitch(
                  label: 'حماية المعاينة',
                  value: prefs.privacyPreview,
                  onChanged: (v) => pn.save(prefs.copyWith(privacyPreview: v)),
                ),
              ),
              ListRow(
                label: 'تذكيرات الدوام والصلاة',
                trailing: AppSwitch(
                  label: 'التذكيرات',
                  value: prefs.notifyShift || prefs.notifyPrayer,
                  onChanged: (v) => pn.save(prefs.copyWith(notifyShift: v, notifyPrayer: v)),
                ),
              ),
              ListRow(label: 'النسخ الاحتياطي المشفّر', value: 'تصدير', onTap: () => _backup(context, ref)),
              ListRow(label: 'استعادة نسخة احتياطية', onTap: () => _restore(context, ref)),
              ListRow(label: 'تصدير بياناتي', value: 'Excel', onTap: () => _exportCsv(ref)),
              ListRow(label: 'حذف جميع البيانات', color: p.red, last: true, onTap: () => _confirmWipe(context, ref)),
            ]),
            const SizedBox(height: 16),
            Center(child: Text('Mihnivo 1.13.0', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 11, color: p.muted))),
          ],
        ),
      ),
    );
  }
}
