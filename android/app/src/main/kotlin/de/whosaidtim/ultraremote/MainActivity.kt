package de.whosaidtim.ultraremote

import android.content.Intent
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
        irChannel?.dispose()
        irChannel = null
        fileChannel = null
        appIconChannel?.setMethodCallHandler(null)
        appIconChannel = null
        super.onDestroy()
    }
}
