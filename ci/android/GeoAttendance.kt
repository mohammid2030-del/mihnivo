package __PKG__

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.os.Build
import android.app.AlarmManager
import android.os.SystemClock
import com.google.android.gms.location.Priority
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingEvent
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationServices
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * الحضور الذكي بالموقع (بدون خدمات مدفوعة): نظام الجهاز يراقب دائرة حول موقع العمل،
 * ونتحقق من المضلع المرسوم، ونحفظ الأحداث بوقتها الفعلي في طابور يعالجه التطبيق.
 * القرار النهائي (حضور/انصراف/استراحة/إضافي) يتخذه محرك التطبيق؛ هنا نعرض إشعارًا فوريًا بأزرار تراجع.
 */
object GeoStore {
    private const val PREFS = "mihnivo_geo"
    fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun config(c: Context): JSONObject? = prefs(c).getString("config", null)?.let { JSONObject(it) }
    fun saveConfig(c: Context, json: String) = prefs(c).edit().putString("config", json).apply()

    @Synchronized
    fun push(c: Context, type: String, at: Long, ref: Long? = null) {
        val q = JSONArray(prefs(c).getString("events", "[]"))
        val e = JSONObject().put("t", type).put("at", at)
        if (ref != null) e.put("ref", ref)
        q.put(e)
        prefs(c).edit().putString("events", q.toString()).apply()
    }

    @Synchronized
    fun drain(c: Context): String {
        val s = prefs(c).getString("events", "[]") ?: "[]"
        prefs(c).edit().putString("events", "[]").apply()
        return s
    }

    /** نقطة داخل المضلع أو قريبة من حدوده بقدر السماحية. */
    fun inside(cfg: JSONObject, lat: Double, lng: Double, tolM: Double): Boolean {
        val poly = cfg.optJSONArray("poly") ?: return true
        val n = poly.length()
        if (n < 3) return true
        var inside = false
        var j = n - 1
        for (i in 0 until n) {
            val a = poly.getJSONArray(i); val b = poly.getJSONArray(j)
            val alat = a.getDouble(0); val alng = a.getDouble(1); val blat = b.getDouble(0); val blng = b.getDouble(1)
            if ((alat > lat) != (blat > lat) && lng < (blng - alng) * (lat - alat) / (blat - alat) + alng) inside = !inside
            j = i
        }
        if (inside) return true
        // المسافة لأقرب ضلع
        val kx = 111320 * Math.cos(Math.toRadians(lat)); val ky = 110540.0
        var best = Double.MAX_VALUE
        j = n - 1
        for (i in 0 until n) {
            val a = poly.getJSONArray(j); val b = poly.getJSONArray(i)
            val ax = (a.getDouble(1) - lng) * kx; val ay = (a.getDouble(0) - lat) * ky
            val bx = (b.getDouble(1) - lng) * kx; val by = (b.getDouble(0) - lat) * ky
            val dx = bx - ax; val dy = by - ay
            val len2 = dx * dx + dy * dy
            val t = if (len2 == 0.0) 0.0 else (-(ax * dx + ay * dy) / len2).coerceIn(0.0, 1.0)
            val cx = ax + t * dx; val cy = ay + t * dy
            best = Math.min(best, Math.sqrt(cx * cx + cy * cy))
            j = i
        }
        return best <= tolM
    }

    /** هل الوقت ضمن نافذة دوام؟ يعيد نهاية النافذة أو -1. */
    fun windowEnd(cfg: JSONObject, t: Long): Long {
        val ws = cfg.optJSONArray("windows") ?: return -1
        for (i in 0 until ws.length()) {
            val w = ws.getJSONArray(i)
            if (t >= w.getLong(0) && t < w.getLong(2)) return w.getLong(2)
        }
        return -1
    }
}

object GeoFence {
    private const val ID = "mihnivo_work"


    fun hasPermission(c: Context): Boolean {
        val fine = ContextCompat.checkSelfPermission(c, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val bg = Build.VERSION.SDK_INT < 29 ||
            ContextCompat.checkSelfPermission(c, Manifest.permission.ACCESS_BACKGROUND_LOCATION) == PackageManager.PERMISSION_GRANTED
        return fine && bg
    }

    private fun intent(c: Context): PendingIntent {
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
        return PendingIntent.getBroadcast(c, 7001, Intent(c, GeofenceReceiver::class.java), flags)
    }

    /** يسجّل أو يلغي المراقبة حسب الإعدادات المحفوظة. يعيد الحالة. */
    fun apply(c: Context): String {
        val client = LocationServices.getGeofencingClient(c)
        client.removeGeofences(intent(c))
        val cfg = GeoStore.config(c)
        if (cfg == null || !cfg.optBoolean("enabled") || !hasPermission(c)) {
            GeoCheck.cancel(c)
            GeoTrack.stop(c)
            return if (cfg == null || !cfg.optBoolean("enabled")) "off" else "no_permission"
        }
        // فحص دوري كل 15 دقيقة تقريبًا: احتياط إن لم يُبلغ النظام عن الدخول أو الخروج
        GeoCheck.schedule(c)
        if (GeoTrack.shouldRun(c)) GeoTrack.start(c) else GeoTrack.stop(c)
        val dwell = cfg.optLong("dwellMs", 120000L).toInt()
        val fence = Geofence.Builder()
            .setRequestId(ID)
            .setCircularRegion(cfg.getDouble("lat"), cfg.getDouble("lng"), cfg.getDouble("radius").toFloat())
            .setExpirationDuration(Geofence.NEVER_EXPIRE)
            .setTransitionTypes(Geofence.GEOFENCE_TRANSITION_DWELL or Geofence.GEOFENCE_TRANSITION_EXIT)
            .setLoiteringDelay(dwell)
            .setNotificationResponsiveness(60_000)
            .build()
        val req = GeofencingRequest.Builder()
            .setInitialTrigger(GeofencingRequest.INITIAL_TRIGGER_DWELL)
            .addGeofence(fence)
            .build()
        return try {
            client.addGeofences(req, intent(c))
                .addOnSuccessListener { GeoStore.prefs(c).edit().putString("fence", "ok").apply() }
                .addOnFailureListener { e -> GeoStore.prefs(c).edit().putString("fence", "error:" + (e.message ?: e.javaClass.simpleName)).apply() }
            "ok"
        } catch (e: SecurityException) {
            "no_permission"
        }
    }
}

object GeoNotify {
    private const val CHANNEL = "geo_attendance"
    const val NOTIF_ID = 7100
    private val fmt = SimpleDateFormat("h:mm a", Locale("ar"))

    fun time(t: Long): String = fmt.format(Date(t))

    private fun ensureChannel(c: Context) {
        if (Build.VERSION.SDK_INT >= 26) {
            val nm = c.getSystemService(NotificationManager::class.java)
            if (nm.getNotificationChannel(CHANNEL) == null) {
                nm.createNotificationChannel(NotificationChannel(CHANNEL, "الحضور بالموقع", NotificationManager.IMPORTANCE_HIGH))
            }
        }
    }

    private fun action(c: Context, code: Int, type: String, ref: Long): PendingIntent {
        val i = Intent(c, GeoActionReceiver::class.java).putExtra("type", type).putExtra("ref", ref)
        return PendingIntent.getBroadcast(c, code, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun show(c: Context, title: String, body: String, actions: List<Triple<String, String, Long>>) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(c, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        ensureChannel(c)
        val open = c.packageManager.getLaunchIntentForPackage(c.packageName)
        val b = NotificationCompat.Builder(c, CHANNEL)
            .setSmallIcon(c.applicationInfo.icon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
        if (open != null) b.setContentIntent(PendingIntent.getActivity(c, 7002, open, PendingIntent.FLAG_IMMUTABLE))
        actions.forEachIndexed { i, (label, type, ref) -> b.addAction(0, label, action(c, 7200 + i, type, ref)) }
        try { NotificationManagerCompat.from(c).notify(NOTIF_ID, b.build()) } catch (_: SecurityException) {}
    }
}

/** منطق الوصول والمغادرة المشترك بين مراقبة النظام والفحص الدوري. */
object GeoEngine {
    fun enter(c: Context, cfg: JSONObject, at: Long) {
        GeoStore.push(c, "enter", at)
        val open = cfg.optBoolean("open")
        val pendingExit = cfg.optLong("pendingExit", 0L)
        when {
            open && pendingExit > 0 -> {
                cfg.put("pendingExit", 0L); GeoStore.saveConfig(c, cfg.toString())
                GeoNotify.show(c, "عدت لموقع العمل", "سُجّلت فترة غيابك من ${GeoNotify.time(pendingExit)} استراحة.", emptyList())
            }
            open -> {}
            GeoStore.windowEnd(cfg, at) > 0 -> {
                cfg.put("open", true).put("openExtra", false).put("openGeo", true).put("openAt", at); GeoStore.saveConfig(c, cfg.toString())
                GeoNotify.show(c, "سجّلنا حضورك ${GeoNotify.time(at)}", "وصلت إلى موقع العمل. إذا كانت زيارة فقط يمكنك التراجع.",
                    listOf(Triple("تراجع (زيارة فقط)", "undoIn", at)))
            }
            else -> {
                cfg.put("askAt", at); GeoStore.saveConfig(c, cfg.toString())
                GeoNotify.show(c, "وصلت خارج وقت دوامك", "هل تم تكليفك بعمل إضافي اليوم؟ إذا نعم يبدأ احتسابه من ${GeoNotify.time(at)}.",
                    listOf(Triple("نعم، ابدأ الإضافي", "otYes", at), Triple("لا، زيارة فقط", "otNo", at)))
            }
        }
    }

    fun exit(c: Context, cfg: JSONObject, at: Long) {
        GeoStore.push(c, "exit", at)
        if (!cfg.optBoolean("open")) return
        val end = GeoStore.windowEnd(cfg, cfg.optLong("openAt", at))
        val ending = cfg.optBoolean("openExtra") || end < 0 || at >= end - 30 * 60_000
        if (ending) {
            cfg.put("open", false); GeoStore.saveConfig(c, cfg.toString())
            GeoNotify.show(c, "سجّلنا انصرافك ${GeoNotify.time(at)}", "غادرت موقع العمل.", listOf(Triple("تراجع (ما زلت أعمل)", "undoOut", at)))
        } else {
            cfg.put("pendingExit", at); GeoStore.saveConfig(c, cfg.toString())
            val grace = cfg.optInt("grace", 45)
            GeoNotify.show(c, "غادرت موقع العمل ${GeoNotify.time(at)}",
                "إن لم تعد خلال $grace دقيقة يُسجَّل انصرافك ${GeoNotify.time(at)}. إن خرجت لاستراحة أو مشوار سيُحسب وقت الغياب استراحة عند عودتك.",
                listOf(Triple("انصرفت", "left", at), Triple("استراحة وسأعود", "onBreak", at)))
        }
    }
}

class GeofenceReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, intent: Intent) {
        val ev = GeofencingEvent.fromIntent(intent) ?: return
        if (ev.hasError()) {
            GeoStore.prefs(c).edit().putString("fence", "event_error:${ev.errorCode}").apply()
            return
        }
        val cfg = GeoStore.config(c) ?: return
        if (!cfg.optBoolean("enabled")) return
        val loc: Location? = ev.triggeringLocation
        val now = System.currentTimeMillis()
        GeoStore.prefs(c).edit().putLong("lastFenceEvent", now).apply()
        GeoTrack.start(c) // أحداث الحدود تسمح ببدء المتابعة من الخلفية
        when (ev.geofenceTransition) {
            Geofence.GEOFENCE_TRANSITION_DWELL -> {
                if (loc != null && !GeoStore.inside(cfg, loc.latitude, loc.longitude, Math.max(40.0, loc.accuracy.toDouble()))) return
                // البقاء يُبلَّغ بعد مهلة التأكد، فوقت الوصول الفعلي قبلها
                GeoEngine.enter(c, cfg, now - cfg.optLong("dwellMs", 120000L))
            }
            Geofence.GEOFENCE_TRANSITION_EXIT -> {
                GeoEngine.exit(c, cfg, loc?.time?.takeIf { it in (now - 600_000)..now } ?: now)
            }
        }
    }
}

/** فحص الموقع كل 15 دقيقة تقريبًا في الخلفية (منبّه النظام، بلا مكتبات إضافية). */
object GeoCheck {
    private fun pi(c: Context): PendingIntent = PendingIntent.getBroadcast(
        c, 7400, Intent(c, GeoCheckReceiver::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    fun schedule(c: Context) {
        val am = c.getSystemService(AlarmManager::class.java) ?: return
        am.setInexactRepeating(AlarmManager.ELAPSED_REALTIME_WAKEUP,
            SystemClock.elapsedRealtime() + AlarmManager.INTERVAL_FIFTEEN_MINUTES, AlarmManager.INTERVAL_FIFTEEN_MINUTES, pi(c))
    }

    fun cancel(c: Context) {
        c.getSystemService(AlarmManager::class.java)?.cancel(pi(c))
    }

    fun evaluate(c: Context, loc: Location?) {
        val cfg = GeoStore.config(c) ?: return
        if (!cfg.optBoolean("enabled")) return
        val now = System.currentTimeMillis()
        val e = GeoStore.prefs(c).edit().putLong("lastCheck", now)
        if (loc == null) { e.putString("lastCheckResult", "no_location").apply(); return }
        val acc = loc.accuracy.toDouble()
        if (acc > 300) { e.putString("lastCheckResult", "inaccurate").apply(); return }
        val inside = GeoStore.inside(cfg, loc.latitude, loc.longitude, acc.coerceIn(40.0, 150.0))
        e.putString("lastCheckResult", if (inside) "inside" else "outside").apply()
        val pr = GeoStore.prefs(c)
        // الخروج يحتاج قراءتين متتاليتين خارج الحدود بفارق دقيقتين على الأقل (تجنّب تذبذب GPS داخل المبنى)
        val firstOut = pr.getLong("firstOut", 0L)
        if (inside) pr.edit().putLong("firstOut", 0L).apply()
        else if (firstOut == 0L) pr.edit().putLong("firstOut", now).apply()
        val open = cfg.optBoolean("open")
        if (inside) {
            val askAt = cfg.optLong("askAt", 0L)
            when {
                open && cfg.optLong("pendingExit", 0L) > 0 -> GeoEngine.enter(c, cfg, now)
                !open && now >= cfg.optLong("skipUntil", 0L) && (askAt == 0L || now - askAt > 3 * 3600_000L) -> GeoEngine.enter(c, cfg, now)
            }
        } else if (open && cfg.optBoolean("openGeo") && cfg.optLong("pendingExit", 0L) == 0L) {
            if (firstOut > 0L && now - firstOut >= 2 * 60_000L) {
                GeoEngine.exit(c, cfg, firstOut)
                pr.edit().putLong("firstOut", 0L).apply()
            }
        }
    }
}

class GeoCheckReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, intent: Intent) {
        val cfg = GeoStore.config(c) ?: return
        if (!cfg.optBoolean("enabled") || !GeoFence.hasPermission(c)) return
        val pending = goAsync()
        val main = android.os.Handler(android.os.Looper.getMainLooper())
        var done = false
        fun finish(loc: Location?) {
            if (done) return
            done = true
            try { GeoCheck.evaluate(c, loc) } catch (_: Throwable) {}
            GeoTrack.start(c)
            pending.finish()
        }
        main.postDelayed({ finish(null) }, 25_000)
        try {
            val client = LocationServices.getFusedLocationProviderClient(c)
            client.getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, null)
                .addOnSuccessListener { loc ->
                    if (loc != null) finish(loc)
                    else client.lastLocation
                        .addOnSuccessListener { l -> finish(l?.takeIf { System.currentTimeMillis() - it.time < 10 * 60_000 }) }
                        .addOnFailureListener { finish(null) }
                }
                .addOnFailureListener { finish(null) }
        } catch (_: Throwable) {
            finish(null)
        }
    }
}

class GeoActionReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, intent: Intent) {
        val type = intent.getStringExtra("type") ?: return
        val ref = intent.getLongExtra("ref", System.currentTimeMillis())
        GeoStore.push(c, type, System.currentTimeMillis(), ref)
        NotificationManagerCompat.from(c).cancel(GeoNotify.NOTIF_ID)
        val cfg = GeoStore.config(c) ?: return
        when (type) {
            "undoIn" -> cfg.put("open", false).put("skipUntil", Math.max(GeoStore.windowEnd(cfg, ref), System.currentTimeMillis() + 3 * 3600_000L))
            "otYes" -> cfg.put("open", true).put("openExtra", true).put("openGeo", true).put("openAt", ref).put("askAt", 0L)
            "otNo" -> cfg.put("skipUntil", System.currentTimeMillis() + 3 * 3600_000L).put("askAt", 0L)
            "left" -> cfg.put("open", false).put("pendingExit", 0L)
            "undoOut" -> cfg.put("open", true)
        }
        GeoStore.saveConfig(c, cfg.toString())
    }
}

/** إعادة تسجيل المراقبة بعد إعادة تشغيل الجهاز أو تحديث التطبيق. */
class GeoBootReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, intent: Intent) {
        try { GeoFence.apply(c) } catch (_: Throwable) {}
    }
}


/**
 * متابعة الموقع أثناء الدوام فقط (خدمة أمامية بإشعار ثابت): قراءة كل دقيقة تقريبًا،
 * فيُسجَّل الحضور والانصراف في وقته حتى والتطبيق مغلق. تتوقف تلقائيًا خارج الدوام.
 */
class GeoTrackService : android.app.Service() {
    private var cb: com.google.android.gms.location.LocationCallback? = null
    private val startedAt = System.currentTimeMillis()

    override fun onBind(intent: Intent?): android.os.IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val c = applicationContext
        if (!GeoTrack.shouldRun(c)) { stopSelf(); return START_NOT_STICKY }
        GeoTrack.ensureChannel(c)
        val open = c.packageManager.getLaunchIntentForPackage(c.packageName)
        val n = NotificationCompat.Builder(c, GeoTrack.CHANNEL)
            .setSmallIcon(c.applicationInfo.icon)
            .setContentTitle("الحضور الذكي يعمل")
            .setContentText("نتابع موقعك أثناء الدوام فقط لتسجيل الحضور والانصراف")
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setContentIntent(open?.let { PendingIntent.getActivity(c, 7501, it, PendingIntent.FLAG_IMMUTABLE) })
            .build()
        try {
            if (Build.VERSION.SDK_INT >= 29) startForeground(GeoTrack.NOTIF_ID, n, android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
            else startForeground(GeoTrack.NOTIF_ID, n)
        } catch (_: Throwable) { stopSelf(); return START_NOT_STICKY }
        if (cb == null) {
            val req = com.google.android.gms.location.LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 60_000L)
                .setMinUpdateIntervalMillis(30_000L)
                .build()
            val callback = object : com.google.android.gms.location.LocationCallback() {
                override fun onLocationResult(r: com.google.android.gms.location.LocationResult) {
                    try { GeoCheck.evaluate(c, r.lastLocation) } catch (_: Throwable) {}
                    if (!GeoTrack.shouldRun(c) || System.currentTimeMillis() - startedAt > 16 * 3600_000L) stopSelf()
                }
            }
            try {
                LocationServices.getFusedLocationProviderClient(c).requestLocationUpdates(req, callback, android.os.Looper.getMainLooper())
                cb = callback
            } catch (_: SecurityException) { stopSelf() }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        cb?.let { LocationServices.getFusedLocationProviderClient(applicationContext).removeLocationUpdates(it) }
        cb = null
        super.onDestroy()
    }
}

object GeoTrack {
    const val CHANNEL = "geo_track"
    const val NOTIF_ID = 7500

    fun ensureChannel(c: Context) {
        if (Build.VERSION.SDK_INT >= 26) {
            val nm = c.getSystemService(NotificationManager::class.java)
            if (nm.getNotificationChannel(CHANNEL) == null) {
                nm.createNotificationChannel(NotificationChannel(CHANNEL, "متابعة الحضور أثناء الدوام", NotificationManager.IMPORTANCE_LOW))
            }
        }
    }

    /** تعمل المتابعة من بداية نافذة الدوام إلى نهايتها، أو ما دام الحضور مفتوحًا بالموقع. */
    fun shouldRun(c: Context): Boolean {
        val cfg = GeoStore.config(c) ?: return false
        if (!cfg.optBoolean("enabled") || !GeoFence.hasPermission(c)) return false
        if (!cfg.optBoolean("track", true)) return false
        val now = System.currentTimeMillis()
        return GeoStore.windowEnd(cfg, now) > 0 || (cfg.optBoolean("open") && cfg.optBoolean("openGeo"))
    }

    fun start(c: Context) {
        if (!shouldRun(c)) return
        try {
            val i = Intent(c, GeoTrackService::class.java)
            if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(i) else c.startService(i)
        } catch (_: Throwable) {
            // أندرويد قد يمنع البدء من الخلفية؛ الفحص الدوري ومراقبة الحدود يغطيان ذلك
        }
    }

    fun stop(c: Context) {
        try { c.stopService(Intent(c, GeoTrackService::class.java)) } catch (_: Throwable) {}
    }
}
