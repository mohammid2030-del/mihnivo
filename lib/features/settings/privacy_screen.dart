import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';

/// سياسة الخصوصية داخل التطبيق (تعمل بدون إنترنت). يجب أن تطابق الصفحة المنشورة.
const privacyUpdated = '12 ديسمبر 2026';

class _Sec {
  final String title;
  final List<String> body; // سطر يبدأ بـ «• » يُعرض كنقطة
  const _Sec(this.title, this.body);
}

const _ar = [
  _Sec('باختصار', [
    'بياناتك تبقى على جهازك. لا يطلب مهنيفو حسابًا، ولا يرسل بياناتك إلينا أو إلى أي جهة، ولا يحتوي على إعلانات أو أدوات تتبع أو تحليلات أو تقارير أعطال.',
  ]),
  _Sec('من نحن', [
    'مهنيفو تطبيق لتنظيم الحياة المهنية: جدول الدوام والمناوبات، الحضور والانصراف، الراتب والعمل الإضافي، الإجازات، والجوانب الشخصية المرتبطة بالعمل. يطوّره ويقدّمه محمد المغربي.',
  ]),
  _Sec('البيانات التي يحفظها التطبيق على جهازك', [
    'يحفظ التطبيق ما تدخله أنت أو ما يسجّله بطلبك، داخل قاعدة بيانات مشفّرة على جهازك فقط، ولا نستلم أيًّا منه:',
    '• اسمك كما تكتبه، ونمط دوامك ومناوباتك.',
    '• سجلات الحضور والانصراف والاستراحات والعمل الإضافي.',
    '• بيانات الراتب التي تدخلها والمبالغ المستلمة ومصاريف الدوام.',
    '• الإجازات، والمواعيد والمناسبات والمهام، والأهداف، وسجلات النوم التي تدخلها يدويًا.',
    '• اليوميات الوظيفية ومرفقاتها، والمستندات التي تضيفها إلى الخزنة.',
    '• حدود موقع العمل التي ترسمها، وسجل الحضور التلقائي بالموقع (إن فعّلته).',
    '• الفعاليات التي تتابعها، وآخر نسخة نزّلتها من قائمة الفعاليات.',
    '• تفضيلاتك وإعداداتك.',
    'سجلات النوم ومؤشر التوازن أدوات تنظيم شخصية، وليست بيانات أو تشخيصات طبية.',
  ]),
  _Sec('الموقع الجغرافي', [
    'استخدام الموقع اختياري بالكامل، ولا يعمل إلا إذا فعّلت «الحضور الذكي بالموقع» ومنحت الإذن:',
    '• أثناء الاستخدام: لتحديد موقعك على الخريطة عند رسم حدود موقع العمل.',
    '• في الخلفية (طوال الوقت): لمعرفة دخولك إلى حدود موقع العمل وخروجك منها وتسجيل الحضور والانصراف تلقائيًا حتى والتطبيق مغلق.',
    'تُعالَج بيانات الموقع على جهازك فقط. يحفظ التطبيق وقت الدخول والخروج ونتيجتهما على سجل حضورك، ولا يحتفظ بمسار تنقلاتك، ولا يرسل موقعك إلينا أو إلى أي جهة.',
    'على أندرويد تعتمد المراقبة على خدمات الموقع في النظام (خدمات Google Play)، ويخضع ما تجمعه هذه الخدمات لإعدادات جهازك وسياسة خصوصية Google، والتطبيق لا يرسل إليها بياناتك.',
    'يمكنك إيقاف الميزة أو سحب إذن الموقع في أي وقت، وتبقى بقية الميزات تعمل.',
  ]),
  _Sec('ما يخرج من جهازك', [
    'يعمل التطبيق دون اتصال، ولا يتصل بالإنترنت إلا في الحالات التالية، ولا تحتوي أيٌّ منها على بياناتك الشخصية:',
    '• سعر الذهب في قسم الأسواق: طلب السعر من xaus.com، ويرى الخادم عنوان الإنترنت (IP).',
    '• الخريطة عند تحديد موقع العمل: طلب صور الخريطة من OpenStreetMap، ويرى الخادم عنوان الإنترنت ومنطقة الخريطة، لا موقعك المسجل ولا حدود موقع عملك.',
    '• قائمة المؤتمرات والفعاليات (اختياري): عند ضغطك «تحديث الآن» أو تفعيلك التحديث التلقائي، يُنزَّل ملف القائمة من GitHub (raw.githubusercontent.com) ويرى الخادم عنوان الإنترنت فقط. لا يُرسَل أي شيء عنك ولا عن الفعاليات التي تتابعها.',
    '• روابط المصادر الرسمية: تُفتح في متصفحك عند ضغطك عليها وتخضع لسياسة الموقع المعني.',
    '• المشاركة: ما تختار مشاركته فقط، والمبالغ مخفية افتراضيًا في بطاقات المشاركة.',
    '• النسخة الاحتياطية: ملف مشفّر بكلمة مرورك تحفظه أنت حيث تشاء، ولا نستطيع فتحه.',
    'لا نبيع البيانات ولا نشاركها، فهي أصلًا لا تصل إلينا.',
  ]),
  _Sec('الصلاحيات وسبب كل منها', [
    '• الإشعارات: تذكيرات المناوبة والاستعداد والصلاة والمواعيد والأهداف، والعدّاد أثناء الدوام.',
    '• الموقع أثناء الاستخدام: تحديد موقعك على الخريطة.',
    '• الموقع طوال الوقت (اختياري): الحضور والانصراف التلقائي.',
    '• البصمة أو رمز الجهاز: قفل التطبيق والخزنة واليوميات، والمصادقة كلها داخل نظام جهازك.',
    '• الملفات: عند اختيارك مستندًا أو صورة، أو استعادة نسخة احتياطية.',
    '• الإنترنت: سعر الذهب وصور الخريطة وتحديث قائمة الفعاليات (اختياري) فقط.',
    '• التشغيل بعد إعادة تشغيل الجهاز: إعادة جدولة التذكيرات ومراقبة موقع العمل.',
  ]),
  _Sec('كيف نحمي بياناتك', [
    '• قاعدة بيانات التطبيق مشفّرة، ومفتاحها في مخزن المفاتيح الآمن في نظام الجهاز.',
    '• مستندات الخزنة ومرفقات اليوميات مشفّرة بمعيار AES-256-GCM.',
    '• النسخة الاحتياطية مشفّرة بمعيار AES-256-GCM بمفتاح مشتق من كلمة مرورك (PBKDF2).',
    '• يمكن إخفاء محتوى التطبيق من شاشة التطبيقات الحديثة، ومنع لقطات الشاشة على أندرويد.',
    '• النسخ الاحتياطي السحابي للنظام معطّل لبيانات التطبيق.',
    '• لا يسجّل التطبيق بياناتك الحساسة في سجلات الأخطاء.',
    'لا يوجد نظام حماية كامل؛ ننصح بتفعيل قفل الجهاز وقفل التطبيق بالبصمة.',
  ]),
  _Sec('التحكم والحذف', [
    '• حذف كل البيانات: من الإعدادات ← حذف جميع البيانات، فتُحذف قاعدة البيانات ومفاتيحها والخزنة والتذكيرات نهائيًا.',
    '• حذف التطبيق يحذف بياناته من جهازك.',
    '• يمكنك تصدير بياناتك في أي وقت، وسحب أي صلاحية من إعدادات الجهاز.',
    'لأننا لا نحتفظ بأي نسخة من بياناتك، لا نستطيع استعادتها إذا حذفتها أو فقدت جهازك دون نسخة احتياطية.',
  ]),
  _Sec('الأطفال', ['التطبيق موجّه للعاملين والبالغين، ولا يجمع بيانات عن عمر المستخدم.']),
  _Sec('التغييرات', [
    'إذا تغيّرت طريقة تعامل التطبيق مع البيانات سنحدّث هذه السياسة وتاريخها. وأي ميزة مستقبلية ترسل بيانات خارج جهازك (مثل نسخ سحابي) ستكون اختيارية ولن تعمل إلا بموافقتك الصريحة.',
  ]),
];

const _en = [
  _Sec('Summary', [
    'Mihnivo keeps your data on your device. It requires no account, sends none of your data to us or anyone else, and contains no ads, trackers, analytics or crash-reporting tools. Developed by Mohammed Almaghrabi.',
  ]),
  _Sec('Data stored on your device', [
    'Your name, work schedule, attendance and breaks, overtime, salary details you enter, work costs, leaves, events, goals, manually logged sleep, journal entries and attachments, vault documents, the workplace boundary you draw, automatic attendance history, the conferences you follow and settings — stored locally in an encrypted database. We never receive it. Sleep and balance features are not medical data or diagnosis.',
  ]),
  _Sec('Location', [
    'Optional, only when you enable Smart Location Attendance. Foreground location places the map; background location detects entering and leaving your workplace to record attendance while the app is closed. Processed on the device only; no movement history is kept and your location is never sent to us or anyone. On Android, monitoring uses system location services (Google Play services), governed by your device settings and Google’s privacy policy.',
  ]),
  _Sec('What leaves your device', [
    'Only: a gold-price request to xaus.com; OpenStreetMap tile requests when the map is shown (they see your IP and map area, not your saved location); an optional download of the events list file from GitHub (raw.githubusercontent.com) when you tap Update or enable auto-update (it sees your IP only; nothing about you or the events you follow is sent); official links you tap; content you choose to share (amounts hidden by default); and backups you export, encrypted with your own password. We do not sell or share data.',
  ]),
  _Sec('Security & control', [
    'Encrypted database with its key in Android Keystore / iOS Keychain; vault and journal attachments with AES-256-GCM; exported backups with AES-256-GCM and a PBKDF2-derived key; optional hiding from recent apps and blocking screenshots on Android; system cloud backup disabled. Settings → Delete all data permanently removes everything; uninstalling also removes app data. We keep no copy and cannot recover deleted data.',
  ]),
];

class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});
  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  bool _english = false;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final secs = _english ? _en : _ar;
    return Scaffold(
      body: SafeArea(
        child: Directionality(
          textDirection: _english ? TextDirection.ltr : TextDirection.rtl,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            children: [
              ScreenHeader(
                title: _english ? 'Privacy Policy' : 'سياسة الخصوصية',
                subtitle: _english ? 'Last updated: December 12, 2026' : 'آخر تحديث: $privacyUpdated',
                trailing: SquareButton(
                  icon: Icons.translate,
                  label: _english ? 'العربية' : 'English',
                  onTap: () => setState(() => _english = !_english),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (i, t) in (_english
                        ? const [(Icons.phone_android, 'On your device only'), (Icons.no_accounts_outlined, 'No account'), (Icons.block, 'No tracking')]
                        : const [(Icons.phone_android, 'على جهازك فقط'), (Icons.no_accounts_outlined, 'بدون حساب'), (Icons.block, 'بدون تتبع')])
                    .indexed)
                  Container(
                    key: ValueKey(i),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: AppColors.green.withAlpha(36), borderRadius: BorderRadius.circular(12)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(t.$1, size: 16, color: p.greenSoft),
                      const SizedBox(width: 6),
                      Text(t.$2, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.greenSoft)),
                    ]),
                  ),
              ]),
              for (final s in secs) ...[
                const SizedBox(height: 22),
                Text(s.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                for (final line in s.body)
                  Padding(
                    padding: EdgeInsetsDirectional.only(start: line.startsWith('• ') ? 6 : 0, bottom: 6),
                    child: Text(line, style: TextStyle(fontSize: 14.5, height: 1.75, color: line.startsWith('• ') ? p.sub : null)),
                  ),
              ],
              if (_english)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text('The Arabic version prevails.', style: TextStyle(fontSize: 12, color: p.muted)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
