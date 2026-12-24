package de.whosaidtim.ultraremote

import android.content.Context
import android.content.Intent
import android.net.wifi.WifiManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Haupt-Activity von Ultra Remote.
 *
 * Registriert die Platform-Channels (IR-Blaster, Datei-Import/Teilen und
 * App-Icon-Form) und reicht eingehende Intents (ACTION_VIEW / ACTION_SEND für
 * `.ultraremote`-Dateien) an den Datei-Kanal weiter.
 */
class MainActivity : FlutterActivity() {

    private var irChannel: IrBlasterChannel? = null
    private var fileChannel: FileIntentChannel? = null
    private var appIconChannel: MethodChannel? = null
    private var multicastChannel: MethodChannel? = null
    private var multicastLock: WifiManager.MulticastLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        irChannel = IrBlasterChannel(this, messenger)
        fileChannel = FileIntentChannel(this, messenger).also { channel ->
            // Beim Kaltstart übergebene Datei vormerken (Dart holt sie per getPendingImport ab).
            channel.captureIntent(intent)
        }
        // App-Icon-Kanal: Android bietet keine öffentliche API, um die
        // tatsächliche Launcher-Maske abzufragen – bewusster Fallback
        // "squircle". Das Dart-ThemeIcon nutzt die Form zusätzlich
        // parametrisierbar (z. B. für die In-App-Vorschau).
        appIconChannel =
            MethodChannel(messenger, "de.whosaidtim.ultraremote/app_icon").also { channel ->
                channel.setMethodCallHandler { call, result ->
                    if (call.method == "getIconShape") {
                        result.success("squircle")
                    } else {
                        result.notImplemented()
                    }
                }
            }
        // Multicast-Sperre für die mDNS-Suche (LAN-Fernbedienungen):
        // Ohne sie verwerfen manche Android-Geräte Multicast-Antworten.
        multicastChannel =
            MethodChannel(messenger, "de.whosaidtim.ultraremote/multicast").also { channel ->
                channel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "acquire" -> {
                            releaseMulticastLock()
                            val wifi =
                                applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
                            multicastLock = wifi?.createMulticastLock("ultra_remote_mdns")?.apply {
                                setReferenceCounted(false)
                                acquire()
                            }
                            result.success(null)
                        }
                        "release" -> {
                            releaseMulticastLock()
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                }
            }
    }

    private fun releaseMulticastLock() {
        multicastLock?.let { lock ->
            if (lock.isHeld) lock.release()
        }
        multicastLock = null
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val channel = fileChannel ?: return
        if (channel.captureIntent(intent)) {
            channel.notifyDart()
        }
    }

    override fun onDestroy() {
        releaseMulticastLock()
        multicastChannel?.setMethodCallHandler(null)
        multicastChannel = null
        irChannel?.dispose()
        irChannel = null
        fileChannel = null
        appIconChannel?.setMethodCallHandler(null)
        appIconChannel = null
        super.onDestroy()
    }
}
