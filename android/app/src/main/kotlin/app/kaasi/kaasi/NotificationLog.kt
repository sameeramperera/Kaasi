package app.kaasi.kaasi

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/** What Kaasi told the user, newest first, for the in-app notifications list. */
object NotificationLog {
    private const val PREFS = "kaasi_notification_log"
    private const val KEEP = 50

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun items(c: Context): JSONArray = prefs(c).getString("items", null)?.let { runCatching { JSONArray(it) }.getOrNull() } ?: JSONArray()

    /** [kind]: nudge, balance, loans, backup or backupFailed. */
    @Synchronized
    fun add(c: Context, kind: String, title: String, text: String) {
        val old = items(c)
        val now = JSONArray().put(JSONObject().put("kind", kind).put("title", title).put("text", text).put("at", System.currentTimeMillis()))
        for (i in 0 until minOf(old.length(), KEEP - 1)) now.put(old.get(i))
        prefs(c).edit().putString("items", now.toString()).apply()
    }

    @Synchronized
    fun read(c: Context): Map<String, Any?> {
        val a = items(c)
        val list = (0 until a.length()).map { i ->
            val o = a.getJSONObject(i)
            mapOf("kind" to o.optString("kind"), "title" to o.optString("title"), "text" to o.optString("text"), "at" to o.optLong("at"))
        }
        return mapOf("items" to list, "seenAt" to prefs(c).getLong("seenAt", 0))
    }

    /** Drops the one posted at [at]. */
    @Synchronized
    fun remove(c: Context, at: Long) {
        val a = items(c)
        val kept = JSONArray()
        for (i in 0 until a.length()) if (a.getJSONObject(i).optLong("at") != at) kept.put(a.get(i))
        prefs(c).edit().putString("items", kept.toString()).apply()
    }

    @Synchronized
    fun seen(c: Context) = prefs(c).edit().putLong("seenAt", System.currentTimeMillis()).apply()

    @Synchronized
    fun clear(c: Context) = prefs(c).edit().remove("items").putLong("seenAt", System.currentTimeMillis()).apply()
}
