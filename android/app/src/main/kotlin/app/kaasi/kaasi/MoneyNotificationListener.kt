package app.kaasi.kaasi

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

/** Keeps notifications with an amount next to a currency until Kaasi opens; ignores the rest. */
class MoneyNotificationListener : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (sbn.packageName == packageName) return
        val extras = sbn.notification.extras
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString() ?: return
        if (!looksLikeMoney("$title $text")) return
        if (CaptureQueue.add(this, sbn.packageName, appName(sbn.packageName), title, text, sbn.postTime)) Reminders.reviewChanged(this)
    }

    private fun appName(pkg: String): String = try {
        packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
    } catch (e: Exception) {
        pkg
    }

    companion object {
        // Any amount next to a currency; the Dart side decides if it's a transaction.
        private const val CODES = "USD|EUR|GBP|INR|LKR|PKR|BDT|NPR|AED|SAR|QAR|KWD|BHD|OMR|EGP|NGN|KES|GHS|ZAR|UGX|TZS|ETB|MAD|" +
            "JPY|CNY|RMB|HKD|TWD|KRW|SGD|MYR|IDR|THB|PHP|VND|AUD|NZD|CAD|MXN|BRL|ARS|CLP|COP|PEN|UYU|" +
            "CHF|SEK|NOK|DKK|PLN|CZK|HUF|RON|BGN|TRY|RUB|UAH|KZT|ILS|ISK"
        private const val SYMBOLS = "R\\$|\\$|€|£|¥|₹|₩|₦|₱|₫|₺|₽|₴|₪|₸|৳|₨|฿|zł|Kč|kr|Ft|RM|Rp|Rs\\.?|lei|лв|руб|грн"
        private val money = Regex("(?i)(($CODES|$SYMBOLS)\\s?\\d)|(\\d\\s?($CODES|$SYMBOLS))")

        fun looksLikeMoney(s: String) = money.containsMatchIn(s)
    }
}

object CaptureQueue {
    private const val PREFS = "kaasi_captures"
    private const val KEY = "items"
    private const val MAX = 200

    /** False for a repost of one already kept. */
    @Synchronized
    fun add(context: Context, pkg: String, app: String, title: String, text: String, time: Long): Boolean {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val list = JSONArray(prefs.getString(KEY, "[]"))
        // Apps repost updated notifications; keep one.
        for (i in 0 until list.length()) {
            val o = list.getJSONObject(i)
            if (o.getString("text") == text && Math.abs(o.getLong("time") - time) < 10 * 60 * 1000) return false
        }
        list.put(JSONObject().put("id", "n$time${text.hashCode()}").put("package", pkg).put("app", app)
            .put("title", title).put("text", text).put("time", time))
        while (list.length() > MAX) list.remove(0)
        prefs.edit().putString(KEY, list.toString()).apply()
        return true
    }

    @Synchronized
    fun size(context: Context): Int = runCatching { JSONArray(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, "[]")).length() }.getOrDefault(0)

    /** Everything waiting, as JSON; empties the list. */
    @Synchronized
    fun take(context: Context): String {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val all = prefs.getString(KEY, "[]") ?: "[]"
        prefs.edit().putString(KEY, "[]").apply()
        return all
    }
}
