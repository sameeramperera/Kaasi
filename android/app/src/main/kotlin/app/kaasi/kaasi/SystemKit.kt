package app.kaasi.kaasi

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/** What a notification asks Kaasi to open. */
object Launch {
    private const val OPEN = "kaasi.open"
    private const val KIND = "kaasi.kind"
    private const val ID = "kaasi.id"

    /** [open] is add (with [kind]), check, or loan (with [id]). */
    fun intent(c: Context, open: String, kind: String? = null, id: String? = null): Intent =
        Intent(c, MainActivity::class.java).apply {
            // A distinct action keeps each PendingIntent apart.
            action = "app.kaasi.kaasi.OPEN.$open.${kind ?: id ?: ""}"
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(OPEN, open)
            kind?.let { putExtra(KIND, it) }
            id?.let { putExtra(ID, it) }
        }

    fun pending(c: Context, code: Int, open: String, kind: String? = null, id: String? = null): PendingIntent =
        PendingIntent.getActivity(c, code, intent(c, open, kind, id), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    /** Null when the intent asks for nothing, or was replayed from Recents. */
    fun read(i: Intent?): Map<String, Any?>? {
        if (i == null || (i.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return null
        val open = i.getStringExtra(OPEN) ?: return null
        return mapOf("open" to open, "kind" to i.getStringExtra(KIND), "id" to i.getStringExtra(ID))
    }
}

/** Android 12+ wallpaper colours (Material You). */
object Palette {
    private val tones = intArrayOf(0, 10, 50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 1000)

    fun read(c: Context): Map<String, Any>? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return null
        fun tones(name: String): Map<String, Long> = buildMap {
            for (t in tones) {
                val id = c.resources.getIdentifier("system_${name}_$t", "color", "android")
                if (id != 0) put(t.toString(), c.getColor(id).toLong() and 0xFFFFFFFFL)
            }
        }
        return mapOf("accent" to tones("accent1"), "neutral" to tones("neutral1"))
    }
}
