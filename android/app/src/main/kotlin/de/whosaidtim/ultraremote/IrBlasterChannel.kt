package de.whosaidtim.ultraremote

import android.content.Context
import android.hardware.ConsumerIrManager
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Nativer Platform-Channel für den IR-Blaster (android.hardware.ConsumerIrManager).
 *
 * Methoden:
 *  - hasIrEmitter           → Boolean
 *  - hasIrReceiver          → Boolean (bestmögliche Erkennung eines IR-Empfängers)
 *  - getCarrierFrequencies  → Liste aus {min, max} in Hertz
 *  - transmit               → sendet {frequencyHz, pattern[]} (Mikrosekunden)
 *
 * Das Senden läuft auf einem eigenen Single-Thread-Executor, damit die
 * Oberfläche nicht blockiert und Signale in der richtigen Reihenfolge gesendet
 * werden (wichtig für Makros).
 */
class IrBlasterChannel(
    context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val appContext = context.applicationContext
    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    init {
        channel.setMethodCallHandler(this)
    }

    private fun irManager(): ConsumerIrManager? =
        appContext.getSystemService(Context.CONSUMER_IR_SERVICE) as? ConsumerIrManager

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasIrEmitter" -> {
                val ir = irManager()
                result.success(ir != null && ir.hasIrEmitter())
            }

            "hasIrReceiver" -> result.success(detectIrReceiver())

            "getCarrierFrequencies" -> {
                val ir = irManager()
                if (ir == null || !ir.hasIrEmitter()) {
                    result.success(emptyList<Map<String, Int>>())
                    return
                }
                try {
                    val ranges = ir.carrierFrequencies?.map {
                        mapOf("min" to it.minFrequency, "max" to it.maxFrequency)
                    } ?: emptyList()
                    result.success(ranges)
                } catch (e: Exception) {
                    result.error(
                        "IR_FREQUENCIES",
                        e.message ?: "Trägerfrequenzen konnten nicht gelesen werden.",
                        null,
                    )
                }
            }

            "transmit" -> {
                val frequencyHz = call.argument<Int>("frequencyHz")
                val rawPattern = call.argument<List<Any?>>("pattern")
                val pattern = rawPattern?.mapNotNull { (it as? Number)?.toInt() }
                if (frequencyHz == null || pattern.isNullOrEmpty()) {
                    result.error(
                        "IR_ARGUMENTS",
                        "Frequenz oder Pulsfolge fehlt.",
                        null,
                    )
                    return
                }
                val ir = irManager()
                if (ir == null || !ir.hasIrEmitter()) {
                    result.error(
                        "IR_NOT_AVAILABLE",
                        "Auf diesem Gerät ist kein IR-Blaster verfügbar.",
                        null,
                    )
                    return
                }
                executor.execute {
                    try {
                        ir.transmit(frequencyHz, pattern.toIntArray())
                        mainHandler.post { result.success(null) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error(
                                "IR_TRANSMIT",
                                e.message ?: "Das IR-Signal konnte nicht gesendet werden.",
                                null,
                            )
                        }
                    }
                }
            }

            else -> result.notImplemented()
        }
    }

    /**
     * Bestmögliche Erkennung eines IR-Empfängers. Android bietet dafür keine
     * offizielle API; daher werden bekannte Hersteller-Features sowie
     * LIRC-/rc-core-Geräte im Kernel geprüft (nur Existenz, kein Zugriff).
     */
    private fun detectIrReceiver(): Boolean {
        try {
            val pm = appContext.packageManager
            val explicitFeatures = listOf(
                "android.hardware.consumerir.receiver",
                "android.hardware.ir.receiver",
                "android.hardware.infrared.receiver",
            )
            for (feature in explicitFeatures) {
                if (pm.hasSystemFeature(feature)) return true
            }
            val features = pm.systemAvailableFeatures
            if (features != null) {
                for (feature in features) {
                    val name = feature.name?.lowercase() ?: continue
                    val isIrName = name.contains("infrared") ||
                        name.contains("consumerir") ||
                        name.startsWith("ir.") ||
                        name.contains(".ir.") ||
                        name.contains("ir_")
                    if (isIrName && name.contains("receiv")) return true
                }
            }
            val dev = File("/dev")
            if (dev.exists() && dev.list()?.any { it.startsWith("lirc") } == true) {
                return true
            }
            val rc = File("/sys/class/rc")
            if (rc.exists() && rc.list()?.isNotEmpty() == true) {
                return true
            }
        } catch (_: Exception) {
            // Bei fehlender Berechtigung gilt kein Empfänger als erkannt.
        }
        return false
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        executor.shutdown()
    }

    companion object {
        const val CHANNEL_NAME = "de.whosaidtim.ultraremote/ir"
    }
}
