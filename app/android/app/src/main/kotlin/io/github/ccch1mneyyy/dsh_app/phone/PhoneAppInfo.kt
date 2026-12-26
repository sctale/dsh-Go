package io.github.ccch1mneyyy.dsh_app.phone

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import java.io.ByteArrayOutputStream

/** Installed apps' names, icons and launcher list for the phone pages. */
internal object PhoneAppInfo {
    private const val ICON_PX = 96
    private const val MAX_PACKAGES = 64
    private const val LAUNCHABLE_CACHE_MS = 30_000L
    private var launchableAt = 0L
    private var launchableCache: List<Map<String, String>> = emptyList()

    /** Launchable apps (package + label), newest cache at most 30 s old. */
    @Synchronized
    fun launchable(ctx: Context): List<Map<String, String>> {
        val now = System.currentTimeMillis()
        if (now - launchableAt in 0 until LAUNCHABLE_CACHE_MS) return launchableCache
        val pm = ctx.packageManager
        val own = ctx.packageName
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val apps = try {
            pm.queryIntentActivities(launcher, 0)
        } catch (_: Exception) {
            emptyList()
        }
            .mapNotNull { ri ->
                val pkg = ri.activityInfo?.packageName ?: return@mapNotNull null
                if (pkg == own) return@mapNotNull null
                val label = runCatching { ri.loadLabel(pm)?.toString()?.trim().orEmpty() }.getOrDefault("")
                pkg to label.ifEmpty { pkg }
            }
            .distinctBy { it.first }
            .sortedWith(compareBy<Pair<String, String>> { it.second.lowercase() }.thenBy { it.first })
            .map { (pkg, label) -> mapOf("package" to pkg, "label" to label) }
        launchableAt = now
        launchableCache = apps
        return apps
    }

    fun read(ctx: Context, packages: List<String>): Map<String, Map<String, Any>> {
        val pm = ctx.packageManager
        return packages.distinct().take(MAX_PACKAGES).mapNotNull { pkg ->
            val info = try {
                pm.getApplicationInfo(pkg, 0)
            } catch (_: PackageManager.NameNotFoundException) {
                return@mapNotNull null
            }
            pkg to mapOf("label" to pm.getApplicationLabel(info).toString(), "icon" to png(pm.getApplicationIcon(info)))
        }.toMap()
    }

    private fun png(icon: android.graphics.drawable.Drawable): ByteArray {
        val bitmap = Bitmap.createBitmap(ICON_PX, ICON_PX, Bitmap.Config.ARGB_8888)
        icon.setBounds(0, 0, ICON_PX, ICON_PX)
        icon.draw(Canvas(bitmap))
        return ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            bitmap.recycle()
            out.toByteArray()
        }
    }
}
