package app.kaasi.kaasi

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/** The widget's add sheet; its engine is started once and kept, so taps are quick. */
class QuickAddActivity : FlutterActivity() {
    override fun getCachedEngineId() = ENGINE

    override fun shouldDestroyEngineWithHost() = false

    override fun getBackgroundMode() = BackgroundMode.transparent

    override fun onCreate(savedInstanceState: Bundle?) {
        warm(this)  // Before super, which looks for the engine.
        super.onCreate(savedInstanceState)
        open(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        open(intent)
    }

    private fun open(i: Intent) {
        val kind = i.getStringExtra(KIND) ?: "expense"
        if (ready) channel?.invokeMethod("open", kind) else waiting = kind
    }

    companion object {
        private const val ENGINE = "kaasi-quick-add"
        private const val KIND = "kaasi.kind"

        private var channel: MethodChannel? = null

        /** Until Dart listens, the tap waits. */
        private var ready = false
        private var waiting: String? = null

        fun warm(c: Context) {
            if (FlutterEngineCache.getInstance().contains(ENGINE)) return
            val app = c.applicationContext
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(app)
            loader.ensureInitializationComplete(app, null)
            val engine = FlutterEngine(app)
            ready = false
            channel = MethodChannel(engine.dartExecutor.binaryMessenger, "kaasi/system").apply {
                setMethodCallHandler { call, result ->
                    when (call.method) {
                        "takeLaunch" -> {
                            ready = true
                            result.success(waiting?.let { mapOf("open" to "add", "kind" to it) })
                            waiting = null
                        }
                        "palette" -> result.success(Palette.read(app))
                        "dataChanged" -> {
                            MainActivity.live?.reload()
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                }
            }
            engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "quickAddMain"))
            FlutterEngineCache.getInstance().put(ENGINE, engine)
        }

        fun pending(c: Context, code: Int, kind: String): PendingIntent = PendingIntent.getActivity(
            c,
            code,
            Intent(c, QuickAddActivity::class.java)
                .setAction("app.kaasi.kaasi.QUICK_ADD.$kind")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                .putExtra(KIND, kind),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
