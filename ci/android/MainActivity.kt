package __PKG__

import android.Manifest
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var encoder: VideoEncoder? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // حماية المعاينة
        MethodChannel(messenger, "mihnivo/secure").setMethodCallHandler { call, result ->
            if (call.method == "setSecure") {
                val on = call.arguments as? Boolean ?: true
                runOnUiThread {
                    if (on) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                }
                result.success(null)
            } else {
                result.notImplemented()
            }
        }

        // الحضور الذكي بالموقع
        MethodChannel(messenger, "mihnivo/geo").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "configure" -> {
                        GeoStore.saveConfig(this, call.arguments as String)
                        result.success(GeoFence.apply(this))
                    }
                    "drain" -> result.success(GeoStore.drain(this))
                    "status" -> {
                        val pr = GeoStore.prefs(this)
                        val lm = getSystemService(android.location.LocationManager::class.java)
                        val on = if (Build.VERSION.SDK_INT >= 28) lm.isLocationEnabled else true
                        result.success(org.json.JSONObject()
                            .put("fence", pr.getString("fence", ""))
                            .put("lastCheck", pr.getLong("lastCheck", 0L))
                            .put("lastCheckResult", pr.getString("lastCheckResult", ""))
                            .put("lastFenceEvent", pr.getLong("lastFenceEvent", 0L))
                            .put("locationOn", on)
                            .put("tracking", GeoTrack.shouldRun(this))
                            .toString())
                    }
                    "permissions" -> result.success(mapOf(
                        "fine" to (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == android.content.pm.PackageManager.PERMISSION_GRANTED),
                        "background" to (Build.VERSION.SDK_INT < 29 ||
                            checkSelfPermission(Manifest.permission.ACCESS_BACKGROUND_LOCATION) == android.content.pm.PackageManager.PERMISSION_GRANTED),
                    ))
                    "requestBackground" -> {
                        if (Build.VERSION.SDK_INT >= 29) requestPermissions(arrayOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION), 7300)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Throwable) {
                result.error("geo", e.javaClass.simpleName, null)
            }
        }

        // ترميز الفيديو محليًا (MediaCodec H.264) — بدون مكتبات خارجية
        MethodChannel(messenger, "mihnivo/video").setMethodCallHandler { call, result ->
            fun run(block: () -> Any?) {
                worker.execute {
                    try {
                        val v = block()
                        main.post { result.success(v) }
                    } catch (e: Throwable) {
                        main.post { result.error("video", e.javaClass.simpleName, null) }
                    }
                }
            }
            when (call.method) {
                "start" -> run {
                    encoder?.cancel()
                    encoder = VideoEncoder(
                        call.argument<String>("path")!!,
                        call.argument<Int>("width")!!,
                        call.argument<Int>("height")!!,
                        call.argument<Int>("fps")!!,
                        call.argument<Int>("bitrate")!!,
                    )
                    null
                }
                "frame" -> run {
                    encoder!!.frame(
                        call.argument<ByteArray>("rgba")!!,
                        call.argument<Int>("w")!!,
                        call.argument<Int>("h")!!,
                    )
                    null
                }
                "finish" -> run {
                    val n = encoder!!.finish()
                    encoder = null
                    n
                }
                "cancel" -> run {
                    encoder?.cancel()
                    encoder = null
                    null
                }
                else -> result.notImplemented()
            }
        }
    }
}
