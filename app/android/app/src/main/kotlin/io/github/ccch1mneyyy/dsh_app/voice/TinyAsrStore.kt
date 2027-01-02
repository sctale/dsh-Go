package io.github.ccch1mneyyy.dsh_app.voice

import android.content.Context
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.zip.GZIPInputStream

/**
 * The Chinese TinyASR model is bundled in the APK (gzip files under assets/tinyasr) and is
 * extracted once into the app's private files directory: the C library loads
 * uncompressed files only. Extraction is offline and size-checked.
 */
object TinyAsrStore {
    private const val MARKER_NAME = "models.v10"
    private const val MARKER = "tinyasr-82df8aa-v10-1"
    private const val ZH_BYTES = 49_852_403L
    private const val VAD_BYTES = 2_204_103L
    private const val PARA_BYTES = 809_036L

    data class Paths(val asr: String, val vad: String, val para: String)

    @Synchronized
    fun ensure(context: Context): Paths {
        val dir = File(context.filesDir, "tinyasr")
        val asr = File(dir, "zh.tzf")
        val vad = File(dir, "silero_vad.onnx")
        val para = File(dir, "tinypar.tpar")
        val marker = File(dir, MARKER_NAME)
        if (marker.isFile && runCatching { marker.readText() }.getOrNull() == MARKER &&
            asr.length() == ZH_BYTES && vad.length() == VAD_BYTES && para.length() == PARA_BYTES
        ) {
            return Paths(asr.absolutePath, vad.absolutePath, para.absolutePath)
        }
        if (!dir.isDirectory && !dir.mkdirs()) throw IOException("Could not create ${dir.absolutePath}")
        marker.delete()
        extract(context, "zh.tzf.gz", asr, ZH_BYTES)
        extract(context, "silero_vad.onnx.gz", vad, VAD_BYTES)
        extract(context, "tinypar.tpar.gz", para, PARA_BYTES)
        marker.writeText(MARKER)
        return Paths(asr.absolutePath, vad.absolutePath, para.absolutePath)
    }

    private fun extract(context: Context, asset: String, out: File, expected: Long) {
        if (out.isFile && out.length() == expected) return
        val tmp = File(out.parentFile, out.name + ".tmp")
        tmp.delete()
        try {
            context.assets.open("flutter_assets/assets/tinyasr/$asset").use { input ->
                GZIPInputStream(input).use { gz ->
                    FileOutputStream(tmp).use { file -> gz.copyTo(file, 1 shl 16) }
                }
            }
            if (tmp.length() != expected) {
                throw IOException("$asset extracted to ${tmp.length()} bytes, expected $expected")
            }
            if (out.exists()) out.delete()
            if (!tmp.renameTo(out)) throw IOException("Could not move $asset into place")
        } catch (error: Throwable) {
            tmp.delete()
            throw error
        }
    }
}
