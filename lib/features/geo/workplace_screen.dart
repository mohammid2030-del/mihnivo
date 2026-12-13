import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/geo.dart';
import '../../services/geo_service.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/inputs.dart';
import '../settings/privacy_screen.dart';

LatLng _ll(GeoPoint p) => LatLng(p.lat, p.lng);
GeoPoint _gp(LatLng p) => GeoPoint(p.latitude, p.longitude);

/// الحضور الذكي بالموقع: الإعدادات والحالة والسجل.
class GeoAttendanceScreen extends ConsumerStatefulWidget {
  const GeoAttendanceScreen({super.key});
  @override
  ConsumerState<GeoAttendanceScreen> createState() => _GeoAttendanceScreenState();
}

class _GeoAttendanceScreenState extends ConsumerState<GeoAttendanceScreen> with WidgetsBindingObserver {
  ({bool fine, bool background})? _perm;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshPerm();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refreshPerm();
  }

  Future<void> _refreshPerm() async {
    final p = await GeoBridge.permissions();
    if (mounted) setState(() => _perm = p);
  }

  Future<void> _askPermissions() async {
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.deniedForever) {
      await Geolocator.openAppSettings();
    } else if (p == LocationPermission.whileInUse) {
      if (!mounted) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('السماح طوال الوقت'),
          content: const Text('ليُسجَّل حضورك وانصرافك تلقائيًا والتطبيق مغلق، اختر «السماح طوال الوقت» في الصفحة التالية.\n\n'
              'يُستخدم الموقع على جهازك فقط لمعرفة دخولك وخروجك من حدود موقع العمل، ولا يُرسل لأي جهة.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لاحقًا')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('متابعة')),
          ],
        ),
      );
      if (go == true) await GeoBridge.requestBackground();
    }
    await _refreshPerm();
    await ref.read(geoRunProvider)();
  }

  Future<void> _save(GeoSettings s) async {
    await ref.read(geoSettingsProvider.notifier).save(s);
    await ref.read(geoRunProvider)();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = ref.watch(geoSettingsProvider).valueOrNull ?? const GeoSettings();
    final st = ref.watch(geoStateProvider).valueOrNull ?? const GeoState();
    final log = ref.watch(geoLogProvider).valueOrNull ?? const GeoLog();
    final perm = _perm;
    final permOk = perm != null && perm.fine && perm.background;
    final place = s.place;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const ScreenHeader(title: 'الحضور الذكي بالموقع', subtitle: 'تسجيل تلقائي عند دخول موقع العمل والخروج منه'),
            const SizedBox(height: 14),
            if (!GeoBridge.supported)
              GlassCard(child: Text('متاح حاليًا على أندرويد فقط.', style: TextStyle(color: p.sub)))
            else ...[
              // الحالة
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Icon(s.enabled && permOk && place != null ? Icons.location_on : Icons.location_off_outlined,
                        color: s.enabled && permOk && place != null ? p.greenSoft : p.muted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        !s.enabled
                            ? 'متوقف'
                            : place == null
                                ? 'حدّد موقع العمل أولًا'
                                : !permOk
                                    ? 'يحتاج إذن الموقع طوال الوقت'
                                    : st.pendingExit != null
                                        ? 'خارج موقع العمل منذ ${timeLabel(st.pendingExit!)} (بانتظار عودتك)'
                                        : 'يعمل — يراقب «${place.name}»',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    AppSwitch(
                      label: 'تفعيل الحضور الذكي',
                      value: s.enabled,
                      onChanged: (v) async {
                        if (v && !permOk) await _askPermissions();
                        await _save(s.copyWith(enabled: v));
                      },
                    ),
                  ]),
                  if (perm != null && (!perm.fine || !perm.background)) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _askPermissions,
                      icon: const Icon(Icons.my_location),
                      label: Text(!perm.fine ? 'السماح بالوصول للموقع' : 'السماح بالموقع طوال الوقت'),
                    ),
                  ],
                ]),
              ),
              if (s.enabled && place != null) ...[
                const SizedBox(height: 12),
                const _GeoDiagnostics(),
              ],
              const SizedBox(height: 12),
              // موقع العمل
              GlassCard(
                padding: EdgeInsets.zero,
                onTap: () async {
                  final r = await Navigator.of(context).push<Workplace>(MaterialPageRoute(builder: (_) => WorkplaceEditor(initial: place)));
                  if (r != null) await _save(s.copyWith(place: r));
                },
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (place != null)
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
                      child: SizedBox(
                        height: 160,
                        child: IgnorePointer(
                          child: FlutterMap(
                            options: MapOptions(initialCameraFit: CameraFit.coordinates(
                                coordinates: [for (final x in place.polygon) _ll(x)], padding: const EdgeInsets.all(30))),
                            children: [
                              satelliteLayer(),
                              PolygonLayer(polygons: [
                                Polygon(points: [for (final x in place.polygon) _ll(x)], color: AppColors.blue.withAlpha(70), borderColor: AppColors.blue, borderStrokeWidth: 2.5),
                              ]),
                              const SimpleAttributionWidget(source: Text(satelliteAttribution, style: TextStyle(fontSize: 10))),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      Icon(Icons.edit_location_alt_outlined, color: p.blueSoft),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(place == null ? 'حدّد موقع العمل' : place.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            place == null ? 'ارسم حدود موقع عملك على الخريطة أو اختر مربعًا حول موقعك' : 'المساحة ${areaM2(place.polygon).round()} م² · اضغط للتعديل',
                            style: TextStyle(fontSize: 12, color: p.muted),
                          ),
                        ]),
                      ),
                      Icon(Icons.chevron_left, color: p.muted),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 18),
              const SectionLabel('كيف يعمل'),
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _how(context, Icons.login, 'عند الوصول ضمن وقت الدوام', 'يُسجّل حضورك بوقت وصولك الفعلي، مع زر «تراجع» إن كانت زيارة فقط.'),
                  _how(context, Icons.more_time, 'عند الوصول خارج وقت الدوام', 'لا يُسجّل حضور. نسألك: هل تم تكليفك بعمل إضافي؟ فإن نعم يُحسب كل الوقت إضافيًا بالثانية.'),
                  _how(context, Icons.local_cafe_outlined, 'خروج مؤقت أثناء الدوام', 'قهوة، بقالة، مشوار عمل: إن عدت خلال المهلة يُحسب الغياب استراحة، وإلا يُسجّل انصرافك بوقت خروجك.'),
                  _how(context, Icons.logout, 'عند المغادرة قرب نهاية الدوام', 'يُسجّل انصرافك فورًا، مع زر «تراجع» إن كنت ما زلت تعمل.'),
                ]),
              ),
              const SizedBox(height: 18),
              const SectionLabel('الإعدادات'),
              GlassCard(
                child: Column(children: [
                  SliderRow(
                    label: 'مهلة الخروج المؤقت قبل تسجيل الانصراف',
                    value: s.graceMinutes.toDouble(),
                    min: 10,
                    max: 120,
                    divisions: 22,
                    display: durationAr(s.graceMinutes),
                    onChanged: (v) => ref.read(geoSettingsProvider.notifier).save(s.copyWith(graceMinutes: v.round())),
                  ),
                  SliderRow(
                    label: 'مدة البقاء داخل الموقع لاعتبار الوصول',
                    value: s.dwellMinutes.toDouble(),
                    min: 1,
                    max: 10,
                    divisions: 9,
                    display: '${s.dwellMinutes} د',
                    onChanged: (v) => ref.read(geoSettingsProvider.notifier).save(s.copyWith(dwellMinutes: v.round())),
                  ),
                  SliderRow(
                    label: 'أقصى حضور مبكر قبل بداية المناوبة',
                    value: s.earlyMinutes.toDouble(),
                    min: 15,
                    max: 240,
                    divisions: 15,
                    display: durationAr(s.earlyMinutes),
                    onChanged: (v) => ref.read(geoSettingsProvider.notifier).save(s.copyWith(earlyMinutes: v.round())),
                  ),
                ]),
              ),
              if (log.items.isNotEmpty) ...[
                const SizedBox(height: 18),
                const SectionLabel('آخر ما سجّله الحضور الذكي'),
                CardList(children: [
                  for (var i = 0; i < log.items.length && i < 12; i++)
                    ListRow(label: log.items[i].$2, value: '${dayMonth(log.items[i].$1)} ${timeLabel(log.items[i].$1)}', last: i == log.items.length - 1 || i == 11),
                ]),
              ],
              const SizedBox(height: 12),
              Text(
                'الموقع يُعالج على جهازك فقط ولا يُرسل لأي جهة. نظام أندرويد يراقب دائرة حول موقع العمل (بحد أدنى 120 م لدقة النظام)، '
                'ثم نتحقق من الحدود التي رسمتها. قد يتأخر التسجيل دقيقة أو دقيقتين حسب الجهاز ووضع توفير البطارية، '
                'والوقت المسجّل هو وقت الوصول أو الخروج الفعلي. الخريطة من OpenStreetMap.',
                style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.7),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrivacyScreen())),
                  icon: const Icon(Icons.privacy_tip_outlined, size: 18),
                  label: const Text('سياسة الخصوصية'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _how(BuildContext context, IconData icon, String t, String d) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: p.blueSoft),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
            Text(d, style: TextStyle(fontSize: 12.5, color: p.sub, height: 1.5)),
          ]),
        ),
      ]),
    );
  }
}

TileLayer osmLayer() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.mihnivo.mihnivo',
      maxNativeZoom: 19,
      maxZoom: 21,
    );

/// صور القمر الصناعي من Esri World Imagery (مجانية دون حساب للاستخدام غير التجاري، مع ذكر المصدر).
TileLayer satelliteLayer() => TileLayer(
      urlTemplate: 'https://services.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
      userAgentPackageName: 'com.mihnivo.mihnivo',
      maxNativeZoom: 19,
      maxZoom: 21,
    );

const satelliteAttribution = 'Esri, Vantor, Earthstar Geographics';

TileLayer mapLayer(bool satellite) => satellite ? satelliteLayer() : osmLayer();

/// تحديد حدود موقع العمل: مربع حول نقطة، أو رسم حر بالنقر.
class WorkplaceEditor extends StatefulWidget {
  const WorkplaceEditor({super.key, this.initial});
  final Workplace? initial;
  @override
  State<WorkplaceEditor> createState() => _WorkplaceEditorState();
}

class _WorkplaceEditorState extends State<WorkplaceEditor> {
  final _map = MapController();
  late final _name = TextEditingController(text: widget.initial?.name ?? 'موقع العمل');
  late int _mode = widget.initial == null ? 0 : 1; // 0 مربع، 1 رسم حر
  double _side = 120;
  late List<GeoPoint> _points = [...?widget.initial?.polygon];
  LatLng? _center;
  bool _locating = false;
  bool _sat = true; // قمر صناعي افتراضيًا
  LatLng? _me;
  double _meAcc = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initial == null) _locate();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return;
      final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 25)));
      final c = LatLng(pos.latitude, pos.longitude);
      _map.move(c, 18.5);
      setState(() {
        _center = c;
        _me = c;
        _meAcc = pos.accuracy;
      });
      if (mounted) toast(context, 'دقة موقعك الحالي ±${pos.accuracy.round()} م');
    } catch (_) {
      if (mounted) toast(context, 'تعذّر تحديد موقعك');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  List<GeoPoint> get _shape {
    if (_mode == 1) return _points;
    final c = _center;
    if (c == null) return const [];
    return Workplace.square(_gp(c), _side).polygon;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final shape = _shape;
    final valid = shape.length >= 3;
    final start = widget.initial?.valid ?? false ? widget.initial!.center : null;

    return Scaffold(
      body: Stack(children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: start == null ? const LatLng(24.7136, 46.6753) : _ll(start),
            initialZoom: start == null ? 12 : 18.5,
            maxZoom: 21,
            onMapReady: () => setState(() => _center = _map.camera.center),
            onPositionChanged: (cam, _) {
              if (_mode == 0) setState(() => _center = cam.center);
            },
            onTap: (_, ll) {
              if (_mode == 1) setState(() => _points = [..._points, _gp(ll)]);
            },
          ),
          children: [
            mapLayer(_sat),
            if (_me != null)
              CircleLayer(circles: [
                CircleMarker(point: _me!, radius: _meAcc, useRadiusInMeter: true, color: Colors.lightBlueAccent.withAlpha(50), borderColor: Colors.lightBlueAccent, borderStrokeWidth: 1),
                CircleMarker(point: _me!, radius: 7, color: Colors.lightBlueAccent, borderColor: Colors.white, borderStrokeWidth: 2.5),
              ]),
            if (valid)
              PolygonLayer(polygons: [
                Polygon(points: [for (final x in shape) _ll(x)], color: AppColors.blue.withAlpha(60), borderColor: AppColors.blue, borderStrokeWidth: 3),
              ]),
            if (valid)
              CircleLayer(circles: [
                CircleMarker(
                  point: _ll(Workplace('', shape).center),
                  radius: Workplace('', shape).triggerRadiusM,
                  useRadiusInMeter: true,
                  color: Colors.transparent,
                  borderColor: AppColors.amber.withAlpha(160),
                  borderStrokeWidth: 1.5,
                ),
              ]),
            if (_mode == 1)
              MarkerLayer(markers: [
                for (final x in _points)
                  Marker(
                    point: _ll(x),
                    width: 16,
                    height: 16,
                    child: Container(decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: AppColors.blue, width: 3))),
                  ),
              ]),
            RichAttributionWidget(attributions: [TextSourceAttribution(_sat ? satelliteAttribution : 'OpenStreetMap contributors')]),
          ],
        ),
        if (_mode == 0) const IgnorePointer(child: Center(child: Icon(Icons.add, size: 30, color: AppColors.blue))),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              SquareButton(icon: Icons.arrow_forward, label: 'رجوع', onTap: () => Navigator.pop(context)),
              const Spacer(),
              SquareButton(
                  icon: _sat ? Icons.map_outlined : Icons.satellite_alt_outlined,
                  label: _sat ? 'خريطة' : 'قمر صناعي',
                  onTap: () => setState(() => _sat = !_sat)),
              const SizedBox(width: 8),
              SquareButton(icon: _locating ? Icons.hourglass_top : Icons.my_location, label: 'موقعي الحالي', onTap: _locate),
            ]),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(24), boxShadow: const [BoxShadow(blurRadius: 18, color: Colors.black26)]),
            child: SafeArea(
              top: false,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Segmented(labels: const ['مربع حول المركز', 'رسم حر'], index: _mode, onChanged: (i) => setState(() => _mode = i)),
                const SizedBox(height: 10),
                if (_mode == 0)
                  SliderRow(
                    label: 'طول الضلع (حرّك الخريطة لوضع المركز)',
                    value: _side,
                    min: 30,
                    max: 600,
                    divisions: 57,
                    display: '${_side.round()} م',
                    onChanged: (v) => setState(() => _side = v),
                  )
                else
                  Row(children: [
                    Expanded(
                      child: Text(
                        _points.length < 3 ? 'انقر على الخريطة لإضافة زوايا حدود موقع العمل (${_points.length}/3 على الأقل)' : '${_points.length} نقاط · ${areaM2(_points).round()} م²',
                        style: TextStyle(fontSize: 12.5, color: p.sub),
                      ),
                    ),
                    IconButton(tooltip: 'تراجع عن آخر نقطة', onPressed: _points.isEmpty ? null : () => setState(() => _points = _points.sublist(0, _points.length - 1)), icon: const Icon(Icons.undo)),
                    IconButton(tooltip: 'مسح', onPressed: _points.isEmpty ? null : () => setState(() => _points = []), icon: const Icon(Icons.delete_outline)),
                  ]),
                TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم الموقع', isDense: true)),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: !valid ? null : () => Navigator.pop(context, Workplace(_name.text.trim().isEmpty ? 'موقع العمل' : _name.text.trim(), shape)),
                  child: const Text('حفظ حدود موقع العمل'),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}


/// تشخيص: أين أنت الآن بالنسبة لحدود العمل، وحالة المراقبة لدى النظام، مع زر «تحقق الآن».
class _GeoDiagnostics extends ConsumerStatefulWidget {
  const _GeoDiagnostics();
  @override
  ConsumerState<_GeoDiagnostics> createState() => _GeoDiagnosticsState();
}

class _GeoDiagnosticsState extends ConsumerState<_GeoDiagnostics> {
  Map<String, dynamic> _st = const {};
  bool _busy = false;
  Timer? _auto;

  @override
  void initState() {
    super.initState();
    _check();
    // تحديث تلقائي كل 30 ثانية ما دامت الشاشة مفتوحة
    _auto = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!_busy) _check();
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    final msg = await ref.read(geoRunProvider)();
    final st = await GeoBridge.status();
    if (!mounted) return;
    setState(() {
      _st = st;
      _busy = false;
    });
    if (msg != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final probe = ref.watch(geoProbeProvider);
    final open = ref.watch(attendanceProvider.notifier).openRecord;
    ref.watch(attendanceProvider);
    final fence = _st['fence'] as String? ?? '';
    final lastCheck = (_st['lastCheck'] as num? ?? 0).toInt();
    final locationOn = _st['locationOn'] as bool? ?? true;
    final tracking = _st['tracking'] as bool? ?? false;

    String where;
    Color c;
    if (probe == null) {
      where = _busy ? 'جارٍ تحديد موقعك…' : 'لم يُحدَّد موقعك بعد';
      c = p.muted;
    } else if (probe.error != null) {
      where = probe.error!;
      c = AppColors.amber;
    } else if (probe.inside) {
      where = 'أنت داخل حدود موقع العمل (دقة ±${probe.accuracyM.round()} م)';
      c = p.greenSoft;
    } else {
      where = 'أنت خارج الحدود بـ ${probe.distanceM.round()} م (دقة ±${probe.accuracyM.round()} م)';
      c = AppColors.amber;
    }

    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.gps_fixed, color: c, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(where, style: TextStyle(fontWeight: FontWeight.w700, color: c))),
        ]),
        const SizedBox(height: 6),
        Text(open == null ? 'لا يوجد حضور مفتوح الآن' : 'حضور مفتوح منذ ${timeLabel(open.checkIn)}${open.source == 'geo' ? ' (بالموقع)' : ''}',
            style: TextStyle(fontSize: 13, color: p.sub)),
        if (!locationOn)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('خدمة الموقع مغلقة في الجهاز — شغّلها من الإعدادات السريعة.', style: TextStyle(fontSize: 13, color: AppColors.amber)),
          ),
        if (fence.startsWith('error') || fence.startsWith('event_error'))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('رفض النظام مراقبة الموقع في الخلفية. تأكد أن «دقة الموقع من Google» مفعّلة. الفحص الدوري يعمل بدلًا منها.',
                style: TextStyle(fontSize: 13, color: AppColors.amber)),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
              tracking
                  ? 'المتابعة المستمرة تعمل الآن (قراءة كل دقيقة تقريبًا أثناء الدوام)'
                  : 'المتابعة المستمرة تبدأ تلقائيًا مع وقت دوامك',
              style: TextStyle(fontSize: 12, color: tracking ? p.greenSoft : p.muted)),
        ),
        if (lastCheck > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('آخر فحص في الخلفية: ${timeLabel(DateTime.fromMillisecondsSinceEpoch(lastCheck))}',
                style: TextStyle(fontSize: 12, color: p.muted)),
          ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _busy ? null : _check,
          icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh),
          label: const Text('تحقق الآن'),
        ),
      ]),
    );
  }
}
