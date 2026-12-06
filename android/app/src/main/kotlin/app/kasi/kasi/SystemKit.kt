package app.kasi.kasi

import android.content.Context
import android.os.Build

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
