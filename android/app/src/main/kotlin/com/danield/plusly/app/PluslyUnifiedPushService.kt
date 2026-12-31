package com.danield.plusly.app

import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import org.unifiedpush.flutter.connector.UnifiedPushService

/**
 * Vervangt de standaard UnifiedPushService zodat de headless achtergrond-engine
 * óók het [NotificationPermissionChannel] (met `wakeScreen`) registreert.
 *
 * Zonder deze registratie krijgt `ScreenWakePermission.wakeScreen()` een
 * MissingPluginException wanneer Plusly door Android uit het geheugen is
 * gehaald en een pushmelding op de achtergrond binnenkomt.
 */
class PluslyUnifiedPushService : UnifiedPushService() {
    override fun getEngine(context: Context): FlutterEngine {
        val engine = super.getEngine(context)
        NotificationPermissionChannel.register(
            engine.dartExecutor.binaryMessenger,
            context.applicationContext
        )
        return engine
    }
}
