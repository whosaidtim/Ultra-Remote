package de.whosaidtim.ultraremote

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * Haupt-Activity von Ultra Remote.
 *
 * Registriert die beiden Platform-Channels (IR-Blaster und Datei-Import/Teilen)
 * und reicht eingehende Intents (ACTION_VIEW / ACTION_SEND für
 * `.ultraremote`-Dateien) an den Datei-Kanal weiter.
 */
class MainActivity : FlutterActivity() {

    private var irChannel: IrBlasterChannel? = null
    private var fileChannel: FileIntentChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        irChannel = IrBlasterChannel(this, messenger)
        fileChannel = FileIntentChannel(this, messenger).also { channel ->
            // Beim Kaltstart übergebene Datei vormerken (Dart holt sie per getPendingImport ab).
            channel.captureIntent(intent)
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
        super.onDestroy()
    }
}
