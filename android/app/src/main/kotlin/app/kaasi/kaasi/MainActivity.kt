package app.kaasi.kaasi

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

// A FragmentActivity so the fingerprint prompt (local_auth) can show.
class MainActivity : FlutterFragmentActivity() {
    private val io = Executors.newSingleThreadExecutor()

    /** The Dart call waiting for a file dialog. */
    private var waiting: MethodChannel.Result? = null
    private var saveBytes: ByteArray? = null

    /** Until Dart takes it. */
    private var launch: Map<String, Any?>? = null
    private var system: MethodChannel? = null
    private var askingToNotify: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Not again after Android recreates the activity.
        if (savedInstanceState == null) launch = Launch.read(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val m = Launch.read(intent) ?: return
        system?.invokeMethod("launch", m) ?: run { launch = m }
    }

    override fun onDestroy() {
        if (live === this) live = null
        super.onDestroy()
    }

    fun reload() = runOnUiThread { system?.invokeMethod("reload", null) }

    private fun mayNotify(): Boolean {
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
        return (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).areNotificationsEnabled()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != ASK_NOTIFY) return
        askingToNotify?.success(mayNotify())
        askingToNotify = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        BackupKit.schedule(this)  // Restores the schedule after an update or a data clear.
        io.execute { Reminders.scheduleAll(this) }  // Reads the database.
        live = this
        // Wallpaper colours, reminders and launches.
        system = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kaasi/system").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeLaunch" -> {
                        result.success(launch)
                        launch = null
                    }
                    "palette" -> result.success(Palette.read(this@MainActivity))
                    // Asked by Dart after its first frame, so the two engines never create the database together.
                    "warmQuickAdd" -> {
                        QuickAddActivity.warm(this@MainActivity)
                        result.success(null)
                    }
                    "setReminders" -> io.execute {
                        Reminders.set(this@MainActivity, call.arguments as String)
                        runOnUiThread { result.success(null) }
                    }
                    "askToNotify" -> when {
                        mayNotify() -> result.success(true)
                        Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED -> {
                            askingToNotify?.success(false)
                            askingToNotify = result
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), ASK_NOTIFY)
                        }
                        else -> result.success(false)  // Turned off in Android settings.
                    }
                    "reviewChanged" -> io.execute {
                        Reminders.reviewChanged(this@MainActivity)
                        runOnUiThread { result.success(null) }
                    }
                    // The fingerprint prompt needs an AppCompat theme before Android 9, which Kaasi doesn't use.
                    "canLock" -> result.success(Build.VERSION.SDK_INT >= 28)
                    "shareImage" -> {
                        val dir = java.io.File(cacheDir, "share").apply { mkdirs() }
                        val file = java.io.File(dir, call.argument<String>("name") ?: "kaasi.png")
                        file.writeBytes(call.argument<ByteArray>("bytes") ?: ByteArray(0))
                        val uri = FileProvider.getUriForFile(this@MainActivity, "$packageName.share", file)
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "image/png"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            putExtra(Intent.EXTRA_TEXT, call.argument<String>("text") ?: "")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(Intent.createChooser(send, null))
                        result.success(null)
                    }
                    // PaddleOCR is built for 64-bit ARM and needs Android 8.
                    "canScanBills" -> result.success(Build.VERSION.SDK_INT >= 26 && Build.SUPPORTED_ABIS.contains("arm64-v8a"))
                    "notifications" -> result.success(NotificationLog.read(this@MainActivity))
                    "notificationsSeen" -> {
                        NotificationLog.seen(this@MainActivity)
                        result.success(null)
                    }
                    "removeNotification" -> {
                        NotificationLog.remove(this@MainActivity, (call.argument<Number>("at") ?: 0).toLong())
                        result.success(null)
                    }
                    "clearNotifications" -> {
                        NotificationLog.clear(this@MainActivity)
                        result.success(null)
                    }
                    "openNotificationSettings" -> {
                        val i = if (Build.VERSION.SDK_INT >= 26) {
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        } else {
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                        }
                        startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // Backup, restore and export file dialogs.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kaasi/data").setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(BackupKit.status(this))
                "setSchedule" -> {
                    BackupKit.setSchedule(this, call.argument<Boolean>("on") == true, call.argument<Int>("hour") ?: 23, call.argument<Int>("minute") ?: 0)
                    result.success(BackupKit.status(this))
                }
                "allowExact" -> {
                    BackupKit.exactSettings(this)?.let { runCatching { startActivity(it) } }
                    result.success(null)
                }
                "setSettings" -> {
                    BackupKit.setSettings(this, call.arguments as String)
                    result.success(null)
                }
                "backupNow" -> io.execute {
                    BackupKit.write(this)
                    runOnUiThread { result.success(BackupKit.status(this)) }
                }
                "choosePlace" -> ask(result, CHOOSE_PLACE, Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "application/json"
                    putExtra(Intent.EXTRA_TITLE, "Kaasi backup.json")
                })
                "openFile" -> ask(result, OPEN_FILE, Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                    putExtra(
                        Intent.EXTRA_MIME_TYPES,
                        arrayOf("application/json", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "application/octet-stream", "text/plain"),
                    )
                })
                "saveFile" -> {
                    saveBytes = call.argument<ByteArray>("bytes")
                    ask(result, SAVE_FILE, Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = call.argument<String>("mime") ?: "application/octet-stream"
                        putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                    })
                }
                else -> result.notImplemented()
            }
        }
        // Notification access and captured notifications.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kaasi/notifications").setMethodCallHandler { call, result ->
            when (call.method) {
                "isEnabled" -> {
                    val me = ComponentName(this, MoneyNotificationListener::class.java).flattenToString()
                    val on = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")?.split(":")?.contains(me) == true
                    result.success(on)
                }
                "openSettings" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(null)
                }
                "take" -> result.success(CaptureQueue.take(this))
                "test" -> {
                    Reminders.test(this, call.argument<String>("title") ?: "", call.argument<String>("text") ?: "")
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        // Keeps the screen on while serving the browser version.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kaasi/screen").setMethodCallHandler { call, result ->
            when (call.method) {
                "keepOn" -> {
                    if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun ask(result: MethodChannel.Result, code: Int, intent: Intent) {
        waiting?.success(null)  // Answers a dialog that never returned.
        waiting = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, code)
        } catch (e: Exception) {
            waiting = null
            result.error("no_picker", "This phone has no file picker.", null)
        }
    }

    @Deprecated("Deprecated in Android; FlutterActivity still delivers it")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode !in listOf(CHOOSE_PLACE, OPEN_FILE, SAVE_FILE)) return
        val result = waiting ?: return
        waiting = null
        val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null) {
            saveBytes = null
            return result.success(null)
        }
        io.execute {
            try {
                val answer: Any? = when (requestCode) {
                    CHOOSE_PLACE -> {
                        BackupKit.setPlace(this, uri)
                        BackupKit.write(this)
                        BackupKit.status(this)
                    }
                    OPEN_FILE -> {
                        val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: ByteArray(0)
                        mapOf("name" to (BackupKit.displayName(this, uri) ?: "file"), "bytes" to bytes)
                    }
                    else -> {
                        contentResolver.openOutputStream(uri, "wt")?.use { it.write(saveBytes ?: ByteArray(0)) }
                        saveBytes = null
                        BackupKit.displayName(this, uri) ?: "file"
                    }
                }
                runOnUiThread { result.success(answer) }
            } catch (e: Exception) {
                runOnUiThread { result.error("file", e.message ?: "The file could not be used.", null) }
            }
        }
    }

    companion object {
        /** So quick add can tell it to reload. */
        var live: MainActivity? = null

        private const val CHOOSE_PLACE = 7101
        private const val OPEN_FILE = 7102
        private const val SAVE_FILE = 7103
        private const val ASK_NOTIFY = 7201
    }
}
