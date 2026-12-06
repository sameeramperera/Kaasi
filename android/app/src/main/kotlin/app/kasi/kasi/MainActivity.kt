package app.kasi.kasi

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val io = Executors.newSingleThreadExecutor()

    /** The Dart call waiting for a file dialog. */
    private var waiting: MethodChannel.Result? = null
    private var saveBytes: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        BackupKit.schedule(this)  // Restores the schedule after an update or a data clear.
        // Wallpaper colours.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kasi/system").setMethodCallHandler { call, result ->
            when (call.method) {
                "palette" -> result.success(Palette.read(this))
                else -> result.notImplemented()
            }
        }
        // Backup, restore and export file dialogs.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kasi/data").setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(BackupKit.status(this))
                "setSchedule" -> {
                    BackupKit.setSchedule(this, call.argument<Boolean>("on") == true, call.argument<Int>("hour") ?: 23, call.argument<Int>("minute") ?: 0)
                    result.success(BackupKit.status(this))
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
                    putExtra(Intent.EXTRA_TITLE, "Kasi backup.json")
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kasi/notifications").setMethodCallHandler { call, result ->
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
                else -> result.notImplemented()
            }
        }
        // Keeps the screen on while serving the browser version.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kasi/screen").setMethodCallHandler { call, result ->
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
        private const val CHOOSE_PLACE = 7101
        private const val OPEN_FILE = 7102
        private const val SAVE_FILE = 7103
    }
}
