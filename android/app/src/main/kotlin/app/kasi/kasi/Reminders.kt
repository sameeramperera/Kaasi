package app.kasi.kasi

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import org.json.JSONObject
import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.util.Calendar
import java.util.Locale
import kotlin.math.abs

/** Daily reminders; each alarm posts, then sets the next day's. */
object Reminders {
    private const val PREFS = "kasi_reminders"
    private const val CHANNEL = "reminders"
    private val kinds = listOf("nudge", "balance", "loans")

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun config(c: Context): JSONObject? = prefs(c).getString("config", null)?.let { runCatching { JSONObject(it) }.getOrNull() }

    /** [json]: {nudge|balance|loans: {on, minutes}, symbol, hide}. */
    fun set(c: Context, json: String) {
        prefs(c).edit().putString("config", json).apply()
        scheduleAll(c)
    }

    fun scheduleAll(c: Context) {
        val cfg = config(c)
        for (k in kinds) {
            val o = cfg?.optJSONObject(k)
            if (o?.optBoolean("on") == true) schedule(c, k, o.optInt("minutes")) else alarms(c).cancel(alarm(c, k))
        }
    }

    private fun alarms(c: Context) = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun alarm(c: Context, kind: String): PendingIntent = PendingIntent.getBroadcast(
        c,
        kinds.indexOf(kind) + 1,
        Intent(c, ReminderReceiver::class.java).setAction("app.kasi.kasi.REMIND.$kind").putExtra("kind", kind),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** Not exact: Android may move it a few minutes. */
    private fun schedule(c: Context, kind: String, minutes: Int) {
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, (minutes / 60).coerceIn(0, 23))
            set(Calendar.MINUTE, (minutes % 60).coerceIn(0, 59))
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)
        }
        alarms(c).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, alarm(c, kind))
    }

    fun fire(c: Context, kind: String) {
        try {
            val cfg = config(c) ?: return
            if (cfg.optJSONObject(kind)?.optBoolean("on") != true) return
            val symbol = cfg.optString("symbol", "")
            val hide = cfg.optBoolean("hide", false)
            when (kind) {
                "nudge" -> nudge(c)
                "balance" -> balances(c, symbol, hide)
                "loans" -> loans(c, symbol, hide)
            }
        } catch (_: Exception) {
            // A missing or busy database: try again tomorrow.
        } finally {
            scheduleAll(c)
        }
    }

    private fun <T> withDb(c: Context, read: (SQLiteDatabase) -> T): T? {
        val file = c.getDatabasePath("kasi.db")
        if (!file.exists()) return null
        val db = SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY)
        return try {
            read(db)
        } finally {
            db.close()
        }
    }

    private fun today(): Pair<Long, Long> {
        val start = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val end = (start.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, 1) }
        return start.timeInMillis to end.timeInMillis
    }

    private fun nudge(c: Context) {
        val (from, to) = today()
        val written = withDb(c) { db ->
            db.rawQuery("SELECT COUNT(*) FROM entries WHERE date >= ? AND date < ?", arrayOf(from.toString(), to.toString())).use { it.moveToFirst(); it.getInt(0) }
        } ?: return
        if (written > 0) return
        post(c, 1, "Nothing written today", "Spent or received anything? Add it before you forget.", Launch.pending(c, 101, "add", kind = "expense"))
    }

    private fun balances(c: Context, symbol: String, hide: Boolean) {
        val rows: List<Pair<String, Double>> = withDb(c) { db ->
            db.rawQuery("SELECT name, balance FROM accounts WHERE is_loan = 0 AND archived = 0 ORDER BY position", null).use { cur ->
                buildList<Pair<String, Double>> { while (cur.moveToNext()) add(cur.getString(0) to cur.getDouble(1)) }
            }
        } ?: return
        if (rows.isEmpty()) return
        val lines = rows.map { (name, v) -> if (hide) name else "$name  ${money(symbol, v)}" }
        val text = if (hide) "Open Kasi to compare them with your bank and wallet." else lines.joinToString(" · ")
        post(c, 2, "Do your balances still match?", text, Launch.pending(c, 102, "check"), if (hide) null else lines)
    }

    private fun loans(c: Context, symbol: String, hide: Boolean) {
        val (from, to) = today()
        val due: List<Triple<String, String, Double>> = withDb(c) { db ->
            db.rawQuery(
                "SELECT id, name, balance FROM accounts WHERE is_loan = 1 AND due_date >= ? AND due_date < ? AND ABS(balance) >= 0.005",
                arrayOf(from.toString(), to.toString()),
            ).use { cur -> buildList<Triple<String, String, Double>> { while (cur.moveToNext()) add(Triple(cur.getString(0), cur.getString(1), cur.getDouble(2))) } }
        } ?: return
        for ((i, loan) in due.withIndex()) {
            val (id, name, balance) = loan
            val amount = if (hide) "" else " ${money(symbol, abs(balance))}"
            val (title, text) = if (balance > 0) {
                "$name should pay you back today" to "They owe you$amount. Tap to record it."
            } else {
                "Pay $name back today" to "You owe$amount. Tap to record it."
            }
            post(c, 1000 + i, title, text, Launch.pending(c, 1000 + (id.hashCode() and 0xFFFF), "loan", id = id))
        }
    }

    private val number = DecimalFormat("#,##0.00", DecimalFormatSymbols(Locale.US))

    private fun money(symbol: String, v: Double): String = (if (v < 0) "−" else "") + "$symbol ${number.format(abs(v))}".trim()

    private fun post(c: Context, id: Int, title: String, text: String, tap: PendingIntent, lines: List<String>? = null) {
        if (Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val b = if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Reminders", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "The reminders you turn on in Settings"
            })
            Notification.Builder(c, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(c)
        }
        b.setSmallIcon(R.drawable.ic_kasi_notify)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(tap)
            .setAutoCancel(true)
            .setStyle(
                if (lines != null) Notification.InboxStyle().also { s -> lines.take(7).forEach(s::addLine) }
                else Notification.BigTextStyle().bigText(text),
            )
        nm.notify(id, b.build())
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val kind = intent.getStringExtra("kind") ?: return
        val done = goAsync()
        Thread {
            try {
                Reminders.fire(context.applicationContext, kind)
            } finally {
                done.finish()
            }
        }.start()
    }
}

/** Alarms are lost on restart and when the clock changes. */
class ReminderRestore : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Reminders.scheduleAll(context.applicationContext)
}
