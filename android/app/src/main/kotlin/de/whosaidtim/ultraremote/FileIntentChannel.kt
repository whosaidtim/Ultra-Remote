package de.whosaidtim.ultraremote

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File

/**
 * Platform-Channel für eingehende und ausgehende `.ultraremote`-Dateien.
 *
 * Eingehend: Die Activity empfängt ACTION_VIEW (Datei antippen) oder
 * ACTION_SEND (Teilen). Der Inhalt wird als UTF-8-Text vorgemerkt und von Dart
 * über `getPendingImport` abgeholt; bei neuen Intents ruft der Kanal Dart über
 * `onFileImport` auf.
 *
 * Ausgehend: `shareFile` teilt eine Datei über FileProvider mit dem MIME-Typ
 * `application/x-ultraremote`, sodass Ultra Remote (und andere kompatible
 * Apps) die Datei direkt wieder öffnen kann.
 */
class FileIntentChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val lock = Any()
    private var pendingImport: Map<String, Any?>? = null

    init {
        channel.setMethodCallHandler(this)
    }

    /** Liest eine Datei aus dem Intent und merkt sie für Dart vor. */
    fun captureIntent(intent: Intent?): Boolean {
        if (intent == null) return false
        val payload: Map<String, Any?> = when (intent.action) {
            Intent.ACTION_VIEW -> {
                val uri = intent.data ?: return false
                readUri(uri, intent.type) ?: return false
            }

            Intent.ACTION_SEND -> {
                val uri = extractStream(intent)
                if (uri != null) {
                    readUri(uri, intent.type) ?: return false
                } else {
                    val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return false
                    mapOf(
                        "name" to (intent.getStringExtra(Intent.EXTRA_SUBJECT)
                            ?: "geteilt.ultraremote"),
                        "content" to text,
                        "mimeType" to intent.type,
                    )
                }
            }

            else -> return false
        }
        synchronized(lock) { pendingImport = payload }
        return true
    }

    /** Informiert Dart, dass eine neue Datei eingegangen ist. */
    fun notifyDart() {
        channel.invokeMethod("onFileImport", null)
    }

    @Suppress("DEPRECATION")
    private fun extractStream(intent: Intent): Uri? {
        val stream = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
        }
        if (stream != null) return stream
        // Manche Apps liefern die geteilte Datei nur über ClipData.
        val clip = intent.clipData ?: return null
        if (clip.itemCount == 0) return null
        return clip.getItemAt(0).uri
    }

    private fun displayName(uri: Uri): String {
        if (uri.scheme == "content") {
            try {
                activity.contentResolver
                    .query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { cursor ->
                        if (cursor.moveToFirst()) {
                            val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                            if (index >= 0) {
                                val name = cursor.getString(index)
                                if (!name.isNullOrBlank()) return name
                            }
                        }
                    }
            } catch (_: Exception) {
                // Kein Zugriff auf den Dateinamen – Fallback unten.
            }
        }
        val segment = uri.lastPathSegment ?: return "import.ultraremote"
        return segment.substringAfterLast('/')
    }

    private fun readUri(uri: Uri, mimeType: String?): Map<String, Any?>? {
        return try {
            val input = activity.contentResolver.openInputStream(uri) ?: return null
            val content = input.use { stream ->
                val out = ByteArrayOutputStream()
                val buffer = ByteArray(16 * 1024)
                var total = 0
                while (true) {
                    val read = stream.read(buffer)
                    if (read < 0) break
                    total += read
                    if (total > MAX_BYTES) {
                        throw IllegalArgumentException(
                            "Die Datei ist zu groß (maximal ${MAX_BYTES / (1024 * 1024)} MB).",
                        )
                    }
                    out.write(buffer, 0, read)
                }
                out.toByteArray().toString(Charsets.UTF_8)
            }
            mapOf(
                "name" to displayName(uri),
                "content" to content,
                "mimeType" to (mimeType ?: activity.contentResolver.getType(uri)),
            )
        } catch (e: Exception) {
            mapOf(
                "name" to displayName(uri),
                "error" to (e.message ?: "Die Datei konnte nicht gelesen werden."),
            )
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getPendingImport" -> {
                val data = synchronized(lock) {
                    val current = pendingImport
                    pendingImport = null
                    current
                }
                result.success(data)
            }

            "shareFile" -> {
                val path = call.argument<String>("path")
                if (path.isNullOrBlank()) {
                    result.error("SHARE_ARGUMENTS", "Der Dateipfad fehlt.", null)
                    return
                }
                val mimeType = call.argument<String>("mimeType")
                    ?: "application/x-ultraremote"
                val title = call.argument<String>("title") ?: "Fernbedienung teilen"
                try {
                    val file = File(path)
                    if (!file.exists()) {
                        result.error("SHARE_MISSING", "Die Datei existiert nicht.", null)
                        return
                    }
                    val uri = FileProvider.getUriForFile(
                        activity,
                        "${activity.packageName}.fileprovider",
                        file,
                    )
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = mimeType
                        putExtra(Intent.EXTRA_STREAM, uri)
                        putExtra(Intent.EXTRA_SUBJECT, title)
                        clipData = ClipData.newUri(activity.contentResolver, file.name, uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    activity.startActivity(Intent.createChooser(send, title))
                    result.success(true)
                } catch (e: Exception) {
                    result.error(
                        "SHARE_FAILED",
                        e.message ?: "Teilen fehlgeschlagen.",
                        null,
                    )
                }
            }

            else -> result.notImplemented()
        }
    }

    companion object {
        const val CHANNEL_NAME = "de.whosaidtim.ultraremote/files"
        private const val MAX_BYTES = 8 * 1024 * 1024
    }
}
