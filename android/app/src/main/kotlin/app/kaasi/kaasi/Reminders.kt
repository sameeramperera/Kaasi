package app.kaasi.kaasi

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
import android.net.Uri
import android.os.Bundle
import android.os.Build
import org.json.JSONObject
import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.util.Calendar
import java.util.Locale
import kotlin.math.abs

/** Daily reminders, plus the review reminder every 2 hours; each alarm posts, then sets the next one. */
object Reminders {
    private const val PREFS = "kaasi_reminders"
    private const val CHANNEL = "reminders"
    private const val REVIEW_CHANNEL = "review"
    private const val REVIEW_ID = 3
    private const val TEST_ID = 4
    private const val REVIEW_EVERY = 2 * 60 * 60 * 1000L
    private val kinds = listOf("nudge", "balance", "loans", "review", "subs")

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun config(c: Context): JSONObject? = prefs(c).getString("config", null)?.let { runCatching { JSONObject(it) }.getOrNull() }

    /** [json]: {nudge|balance|loans: {on, minutes}, symbol, hide}. */
    fun set(c: Context, json: String) {
        prefs(c).edit().putString("config", json).apply()
        scheduleAll(c)
    }

    /** [restart]: alarms were lost (restart, clock change), so the review one is set again too. */
    fun scheduleAll(c: Context, restart: Boolean = false) {
        val cfg = config(c)
        for (k in kinds) {
            val o = cfg?.optJSONObject(k)
            when {
                o?.optBoolean("on") != true -> alarms(c).cancel(alarm(c, k)).also { if (k == "review") prefs(c).edit().remove("reviewAt").apply() }
                k == "review" -> scheduleReview(c, restart)
                else -> schedule(c, k, o.optInt("minutes"))
            }
        }
        reviewChanged(c)
    }

    /** Payments waiting in Kaasi, plus captured ones Kaasi has not read yet. */
    private fun waiting(c: Context): Int =
        (runCatching { withDb(c) { db -> db.rawQuery("SELECT COUNT(*) FROM detections", null).use { it.moveToFirst(); it.getInt(0) } } }.getOrNull() ?: 0) +
            CaptureQueue.size(c)

    /** Updates the icon badge; clears the review notification when nothing waits. */
    fun reviewChanged(c: Context) {
        val n = waiting(c)
        Badge.set(c, n)
        if (n == 0) {
            (c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(REVIEW_ID)
            return
        }
        if (config(c)?.optJSONObject("review")?.optBoolean("on") == true) scheduleReview(c, false)
    }

    /** In 2 hours, moved out of the night (10 PM to 8 AM); kept if one is already set. */
    private fun scheduleReview(c: Context, restart: Boolean) {
        val p = prefs(c)
        val now = System.currentTimeMillis()
        if (!restart && p.getLong("reviewAt", 0) > now) return
        if (waiting(c) == 0) return
        val next = Calendar.getInstance().apply {
            timeInMillis = now + REVIEW_EVERY
            val h = get(Calendar.HOUR_OF_DAY)
            if (h >= 22 || h < 8) {
                if (h >= 22) add(Calendar.DAY_OF_YEAR, 1)
                set(Calendar.HOUR_OF_DAY, 8)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
            }
        }
        p.edit().putLong("reviewAt", next.timeInMillis).apply()
        alarms(c).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, alarm(c, "review"))
    }

    private fun alarms(c: Context) = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun alarm(c: Context, kind: String): PendingIntent = PendingIntent.getBroadcast(
        c,
        kinds.indexOf(kind) + 1,
        Intent(c, ReminderReceiver::class.java).setAction("app.kaasi.kaasi.REMIND.$kind").putExtra("kind", kind),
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
                "review" -> review(c)
                "subs" -> renewals(c, cfg)
            }
        } catch (_: Exception) {
            // A missing or busy database: try again tomorrow.
        } finally {
            if (kind == "review") prefs(c).edit().remove("reviewAt").apply()
            scheduleAll(c)
        }
    }

    private fun <T> withDb(c: Context, read: (SQLiteDatabase) -> T): T? {
        val file = c.getDatabasePath("kaasi.db")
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
        post(c, "nudge", 1, "Nothing written today", "Spent or received anything? Add it before you forget.", QuickAddActivity.pending(c, 101, "expense"))
    }

    private fun balances(c: Context, symbol: String, hide: Boolean) {
        val rows: List<Pair<String, Double>> = withDb(c) { db ->
            db.rawQuery("SELECT name, balance FROM accounts WHERE is_loan = 0 AND archived = 0 ORDER BY position", null).use { cur ->
                buildList<Pair<String, Double>> { while (cur.moveToNext()) add(cur.getString(0) to cur.getDouble(1)) }
            }
        } ?: return
        if (rows.isEmpty()) return
        val lines = rows.map { (name, v) -> if (hide) name else "$name  ${money(symbol, v)}" }
        val text = if (hide) "Open Kaasi to compare them with your bank and wallet." else lines.joinToString(" · ")
        post(c, "balance", 2, "Do your balances still match?", text, Launch.pending(c, 102, "check"), if (hide) null else lines)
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
            post(c, "loans", 1000 + i, title, text, Launch.pending(c, 1000 + (id.hashCode() and 0xFFFF), "loan", id = id))
        }
    }

    /** Today's subscription reminders, worded by Kaasi when it last saved them. */
    private fun renewals(c: Context, cfg: JSONObject) {
        val events = cfg.optJSONArray("subEvents") ?: return
        val now = Calendar.getInstance()
        val today = String.format(Locale.US, "%04d-%02d-%02d", now.get(Calendar.YEAR), now.get(Calendar.MONTH) + 1, now.get(Calendar.DAY_OF_MONTH))
        var n = 0
        for (i in 0 until events.length()) {
            val e = events.optJSONObject(i) ?: continue
            if (e.optString("day") != today) continue
            post(c, "subscription", 3000 + n++, e.optString("title"), e.optString("text"), Launch.pending(c, 104, "subs"))
        }
    }

    private fun review(c: Context) {
        val n = waiting(c)
        if (n == 0) return
        val title = if (n == 1) "1 payment to review" else "$n payments to review"
        post(c, "review", REVIEW_ID, title, "Tap to check them and add them to your spending.", Launch.pending(c, 103, "review"), number = n, channel = REVIEW_CHANNEL)
    }

    private val number = DecimalFormat("#,##0.00", DecimalFormatSymbols(Locale.US))

    private fun money(symbol: String, v: Double): String = (if (v < 0) "−" else "") + "$symbol ${number.format(abs(v))}".trim()

    /** A bank message as a real notification, from the template editor. */
    fun test(c: Context, title: String, text: String) =
        post(c, "review", TEST_ID, title, text, Launch.pending(c, 103, "review"), channel = REVIEW_CHANNEL, log = false)

    private fun post(c: Context, kind: String, id: Int, title: String, text: String, tap: PendingIntent, lines: List<String>? = null, number: Int = 0, channel: String = CHANNEL, log: Boolean = true) {
        if (log) NotificationLog.add(c, kind, title, text)  // Listed in Kaasi even when Android notifications are off.
        if (Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val b = if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Reminders", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "The reminders you turn on in Settings"
            })
            nm.createNotificationChannel(NotificationChannel(REVIEW_CHANNEL, "Payments to review", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Every 2 hours while found payments wait, not at night"
                setShowBadge(true)
            })
            Notification.Builder(c, channel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(c)
        }
        b.setSmallIcon(R.drawable.ic_kaasi_notify)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(tap)
            .setAutoCancel(true)
            .setNumber(number)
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

/** Alarms are lost on restart and when the clock changes; set again when exact alarms are allowed. */
class ReminderRestore : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val done = goAsync()
        Thread {
            try {
                BackupKit.schedule(context.applicationContext)
                Reminders.scheduleAll(context.applicationContext, restart = true)
            } finally {
                done.finish()
            }
        }.start()
    }
}

/** The count on the app icon. Most launchers take it from the review notification; Honor and Huawei need this call. */
object Badge {
    fun set(c: Context, n: Int) {
        val activity = c.packageManager.getLaunchIntentForPackage(c.packageName)?.component?.className ?: return
        val extra = Bundle().apply {
            putString("package", c.packageName)
            putString("class", activity)
            putInt("badgenumber", n)
        }
        for (host in listOf("com.hihonor.android.launcher.settings", "com.huawei.android.launcher.settings")) {
            try {
                c.contentResolver.call(Uri.parse("content://$host/badge/"), "change_badge", null, extra)
            } catch (_: Exception) {
                // Another launcher.
            }
        }
    }
}
