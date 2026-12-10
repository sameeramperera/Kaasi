package app.kasi.kasi

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.os.Build
import androidx.core.app.AlarmManagerCompat
import androidx.work.WorkManager
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/** The backup file: every database row and the shared settings, written now or daily by [BackupAlarm]. */
object BackupKit {
    private const val PREFS = "kasi_backup"
    private const val OLD_WORK = "kasi-daily-backup"

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun status(c: Context): Map<String, Any?> {
        val p = prefs(c)
        val uri = p.getString("uri", null)
        return mapOf(
            "on" to (p.getBoolean("on", false) && uri != null),
            "hour" to p.getInt("hour", 23),
            "minute" to p.getInt("minute", 0),
            "fileName" to p.getString("fileName", null),
            "folder" to p.getString("folder", null),
            "lastAt" to (if (p.contains("lastAt")) p.getLong("lastAt", 0) else null),
            "lastError" to p.getString("lastError", null),
            "exact" to canExact(c),
        )
    }

    fun setSchedule(c: Context, on: Boolean, hour: Int, minute: Int) {
        prefs(c).edit().putBoolean("on", on).putInt("hour", hour.coerceIn(0, 23)).putInt("minute", minute.coerceIn(0, 59)).apply()
        schedule(c)
    }

    fun setSettings(c: Context, json: String) = prefs(c).edit().putString("settings", json).apply()

    private fun alarms(c: Context) = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    /** Android 12+ asks the person before an app may wake at an exact time. */
    fun canExact(c: Context): Boolean = AlarmManagerCompat.canScheduleExactAlarms(alarms(c))

    private fun alarm(c: Context): PendingIntent = PendingIntent.getBroadcast(
        c,
        0,
        Intent(c, BackupAlarm::class.java).setAction("app.kasi.kasi.BACKUP"),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** The next backup time; each alarm backs up, then sets the next one. */
    fun schedule(c: Context) {
        val p = prefs(c)
        // Older versions used WorkManager, which ran hours late.
        runCatching { WorkManager.getInstance(c).cancelUniqueWork(OLD_WORK) }
        if (!p.getBoolean("on", false) || p.getString("uri", null) == null) {
            alarms(c).cancel(alarm(c))
            return
        }
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, p.getInt("hour", 23))
            set(Calendar.MINUTE, p.getInt("minute", 0))
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)
        }
        if (canExact(c)) {
            AlarmManagerCompat.setExactAndAllowWhileIdle(alarms(c), AlarmManager.RTC_WAKEUP, next.timeInMillis, alarm(c))
        } else {
            AlarmManagerCompat.setAndAllowWhileIdle(alarms(c), AlarmManager.RTC_WAKEUP, next.timeInMillis, alarm(c))  // Up to an hour late.
        }
    }

    /** The system page where the person lets Kasi back up on time. */
    fun exactSettings(c: Context): Intent? =
        if (Build.VERSION.SDK_INT >= 31) Intent(android.provider.Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:${c.packageName}")) else null

    /** Keeps write access to the chosen file across restarts. */
    fun setPlace(c: Context, uri: Uri) {
        val p = prefs(c)
        p.getString("uri", null)?.let { old ->
            if (old != uri.toString()) {
                try {
                    c.contentResolver.releasePersistableUriPermission(Uri.parse(old), Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                } catch (_: Exception) {
                }
            }
        }
        c.contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        p.edit()
            .putString("uri", uri.toString())
            .putString("fileName", displayName(c, uri) ?: "Kasi backup.json")
            .putString("folder", folderOf(uri))
            .apply()
        schedule(c)
    }

    /** False, with lastError set, if it failed. */
    @Synchronized
    fun write(c: Context): Boolean {
        val ok = writeFile(c)
        val p = prefs(c)
        if (ok) NotificationLog.add(c, "backup", "Backup saved", "Written to ${p.getString("fileName", null) ?: "your backup file"}.")
        else NotificationLog.add(c, "backupFailed", "Backup failed", p.getString("lastError", null) ?: "The backup could not be written.")
        return ok
    }

    private fun writeFile(c: Context): Boolean {
        val p = prefs(c)
        val uri = p.getString("uri", null)?.let(Uri::parse)
        if (uri == null) {
            p.edit().putString("lastError", "Choose where to keep the backup first.").apply()
            return false
        }
        return try {
            val bytes = dump(c, p.getString("settings", null)).toString(1).toByteArray(Charsets.UTF_8)
            val out = try {
                c.contentResolver.openOutputStream(uri, "wt")
            } catch (_: Exception) {
                c.contentResolver.openOutputStream(uri, "w")  // Not every provider supports "wt".
            } ?: throw IllegalStateException("The backup file can't be opened.")
            out.use { it.write(bytes) }
            p.edit().putLong("lastAt", System.currentTimeMillis()).remove("lastError").apply()
            true
        } catch (e: SecurityException) {
            p.edit().putString("lastError", "Kasi can no longer write there. Choose the place again.").apply()
            false
        } catch (e: Exception) {
            p.edit().putString("lastError", e.message ?: "The backup could not be written.").apply()
            false
        }
    }

    private fun dump(c: Context, settings: String?): JSONObject {
        val file = c.getDatabasePath("kasi.db")
        if (!file.exists()) throw IllegalStateException("There is nothing to back up yet.")
        val db = SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY)
        try {
            val out = JSONObject()
                .put("app", "kasi")
                .put("format", 1)
                .put("created", System.currentTimeMillis())
            for ((table, order) in listOf("accounts" to "position", "entries" to "date", "categories" to "rowid", "detections" to "at")) {
                val rows = JSONArray()
                try {
                    db.rawQuery("SELECT * FROM $table ORDER BY $order", null).use { cur ->
                        while (cur.moveToNext()) rows.put(row(cur))
                    }
                } catch (_: Exception) {
                    // Older database without this table.
                }
                out.put(table, rows)
            }
            out.put("settings", settings?.let { runCatching { JSONObject(it) }.getOrNull() } ?: JSONObject())
            return out
        } finally {
            db.close()
        }
    }

    private fun row(cur: Cursor): JSONObject {
        val o = JSONObject()
        for (i in 0 until cur.columnCount) {
            o.put(
                cur.getColumnName(i),
                when (cur.getType(i)) {
                    Cursor.FIELD_TYPE_INTEGER -> cur.getLong(i)
                    Cursor.FIELD_TYPE_FLOAT -> cur.getDouble(i)
                    Cursor.FIELD_TYPE_STRING -> cur.getString(i)
                    else -> JSONObject.NULL
                },
            )
        }
        return o
    }

    fun displayName(c: Context, uri: Uri): String? = try {
        c.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null }
    } catch (_: Exception) {
        null
    }

    /** The parent folder name, when the document id has a path. */
    private fun folderOf(uri: Uri): String? = try {
        val id = DocumentsContract.getDocumentId(uri)
        val path = id.substringAfter(':', "")
        val parts = path.split('/').filter { it.isNotEmpty() }
        when {
            parts.size >= 2 -> parts[parts.size - 2]
            parts.size == 1 -> if (id.startsWith("primary")) "Phone storage" else null
            else -> null
        }
    } catch (_: Exception) {
        null
    }
}

class BackupAlarm : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val done = goAsync()
        Thread {
            try {
                BackupKit.write(context.applicationContext)  // Failures show in Settings.
            } finally {
                BackupKit.schedule(context.applicationContext)
                done.finish()
            }
        }.start()
    }
}
