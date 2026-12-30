package com.danield.plusly.app

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Leest of Android het scherm mag aanzetten voor een volledig schermmelding
 * (full-screen intent), opent de bijbehorende systeeminstelling, en kan het
 * vergrendelde scherm kort laten oplichten wanneer een pushmelding binnenkomt.
 *
 * Vanaf Android 14 is USE_FULL_SCREEN_INTENT voor bericht-apps standaard
 * UIT: het systeem geeft de toestemming niet automatisch, de gebruiker moet
 * 'Volledige schermmeldingen' aanzetten in de app-instellingen. Bovendien
 * opent fullScreenIntent met showOnLockScreen="false" het scherm niet altijd;
 * een korte PowerManager-wakelock met ACQUIRE_CAUSES_WAKEUP licht het
 * vergrendelde scherm wél betrouwbaar op zonder de app te openen.
 */
object NotificationPermissionChannel {
    const val CHANNEL = "com.danield.plusly.app/notification_permission"

    @Volatile
    private var lastWakeElapsedMs: Long = 0L

    fun register(messenger: BinaryMessenger, context: Context) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "canUseFullScreenIntent" -> result.success(canUseFullScreenIntent(context))
                "openFullScreenIntentSettings" -> {
                    openSettings(context)
                    result.success(true)
                }
                "wakeScreen" -> {
                    val durationMs = (call.argument<Number>("durationMs")?.toLong() ?: 3000L)
                        .coerceIn(1000L, 5000L)
                    result.success(wakeScreen(context, durationMs))
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Onder Android 14 is de toestemming automatisch gegeven. */
    fun canUseFullScreenIntent(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return true
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return false
        return manager.canUseFullScreenIntent()
    }

    /**
     * Licht het vergrendelde scherm kort op bij een binnenkomende melding.
     * Respecteert Niet storen (DND) en throttlet bij een push-burst.
     */
    @Suppress("DEPRECATION")
    fun wakeScreen(context: Context, durationMs: Long = 3000L): Boolean {
        return try {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            if (nm != null) {
                val filter = nm.currentInterruptionFilter
                if (filter != NotificationManager.INTERRUPTION_FILTER_ALL &&
                    filter != NotificationManager.INTERRUPTION_FILTER_UNKNOWN
                ) {
                    return false
                }
            }

            val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
                ?: return false
            if (pm.isInteractive) return false

            val now = SystemClock.elapsedRealtime()
            if (now - lastWakeElapsedMs < 3000L) return false
            lastWakeElapsedMs = now

            val wakeLock = pm.newWakeLock(
                PowerManager.SCREEN_BRIGHT_WAKE_LOCK or
                    PowerManager.ACQUIRE_CAUSES_WAKEUP or
                    PowerManager.ON_AFTER_RELEASE,
                "Plusly:NotificationWake"
            )
            wakeLock.acquire(durationMs)
            true
        } catch (_: Throwable) {
            false
        }
    }

    /** Open de schermmelding-instellingen van deze app. */
    fun openSettings(context: Context) {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT)
                .setData(Uri.parse("package:" + context.packageName))
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                .setData(Uri.parse("package:" + context.packageName))
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    }
}
