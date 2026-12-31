package com.danield.plusly.app

import io.flutter.embedding.android.FlutterFragment
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

import android.content.Context
import android.content.Intent
import android.os.Bundle

import org.unifiedpush.android.connector.UnifiedPush as UpConnector

class MainActivity : FlutterFragmentActivity() {
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleWidgetIntent(intent)
    }

    // Gebruik TextureView i.p.v. SurfaceView op Android: op Android 16/17 houdt
    // FlutterSurfaceView na schermrotatie de oude portret-breedte/hoogte vast
    // (halve scherm zwart). TextureView schaalt altijd netjes mee met de view.
    override fun getRenderMode(): RenderMode = RenderMode.texture

    override fun createFlutterFragment(): FlutterFragment =
        super.createFlutterFragment().apply {
            arguments?.putBoolean("destroy_engine_with_fragment", false)
        }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleWidgetIntent(intent)
    }
    private fun handleWidgetIntent(intent: Intent) {
        if (intent.action == "com.danield.plusly.app.OPEN_CHAT") {
            val chatId = intent.getStringExtra("chatId")
            if (chatId != null && engine != null) {
                val channel = io.flutter.plugin.common.MethodChannel(engine!!.dartExecutor.binaryMessenger, "com.danield.plusly.app/widget")
                channel.invokeMethod("openChat", chatId)
            }
        }
    }
    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        return provideEngine(applicationContext)
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.danield.plusly.app/widget_data").setMethodCallHandler { call, result ->
            when (call.method) {
                "getWidgetDataPath" -> {
                    val path = filesDir.resolve("chat_widget_data.json").absolutePath
                    result.success(path)
                }
                else -> result.notImplemented()
            }
        }
        // Gedeelde content-URI's (met name video's uit Google Foto's) kunnen
        // niet rechtstreeks door XFile worden gelezen. Native naar de cache
        // kopiëren maakt er een gewoon leesbaar bestandspad van.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ShareFileChannel.CHANNEL
        ).setMethodCallHandler(ShareFileChannel(applicationContext))

        // Brug naar de UnifiedPush-connector voor een echte "alles wissen"-reset.
        // De Flutter-plugin (unifiedpush_android) stelt alleen `unregister(instance)`
        // bloot, maar dat verwijdert de distributeur NIET zolang er oude
        // wees-instanties in de opslag staan (bijv. de clientName-instanties van
        // vóór de `default`-fix). removeDistributor() wist álle instanties én de
        // opgeslagen distributeur, zodat getDistributor() weer null geeft en het
        // keuzemenu (ntfy / Sunup / ...) opnieuw verschijnt.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.danield.plusly.app/unifiedpush").setMethodCallHandler { call, result ->
            when (call.method) {
                "removeDistributor" -> {
                    try {
                        UpConnector.removeDistributor(this)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("remove_distributor_failed", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        // Telefoonboek: alleen lezen, zodat een contact gedeeld kan worden.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ContactsChannel.CHANNEL).setMethodCallHandler(
            ContactsChannel(this)
        )
        // Kan het scherm oplichten bij een melding? Vanaf Android 14 is die
        // toestemming voor bericht-apps standaard uit.
        NotificationPermissionChannel.register(
            flutterEngine.dartExecutor.binaryMessenger,
            applicationContext
        )
        // Plan de eerste keepalive-alarm bij elke app-start. Elk volgende
        // alarm plant zichzelf opnieuw (zie PushKeepAliveReceiver).
        com.danield.plusly.app.PushKeepAliveReceiver.planVolgende(this)
    }
    companion object {
        var engine: FlutterEngine? = null
        fun provideEngine(context: Context): FlutterEngine {
            val eng = engine ?: FlutterEngine(context.applicationContext, emptyArray(), true, false)
            engine = eng
            return eng
        }
    }
}
