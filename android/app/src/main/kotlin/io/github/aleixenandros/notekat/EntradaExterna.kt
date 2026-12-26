package io.github.aleixenandros.notekat

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Lo que otras aplicaciones entregan a Notekat: archivos abiertos con ella,
 * texto o archivos compartidos y enlaces `notekat://`. Espera aquí hasta que
 * Dart lo pide con `pendientes`; con `llega` se le avisa de que hay algo.
 */
class EntradaExterna(private val contexto: Context) {
    private val principal = Handler(Looper.getMainLooper())
    private val copias = Executors.newSingleThreadExecutor()
    private val pendientes = mutableListOf<Map<String, Any?>>()

    var canal: MethodChannel? = null
        set(valor) {
            field?.setMethodCallHandler(null)
            field = valor
            valor?.setMethodCallHandler { llamada, respuesta ->
                if (llamada.method == "pendientes") {
                    respuesta.success(ArrayList(pendientes))
                    pendientes.clear()
                } else {
                    respuesta.notImplemented()
                }
            }
        }

    fun recibir(intent: Intent) {
        when (intent.action) {
            Intent.ACTION_VIEW -> {
                val uri = intent.data ?: return
                if (uri.scheme.equals("notekat", ignoreCase = true)) {
                    entregar(mapOf("enlace" to uri.toString()))
                } else {
                    copiar(listOf(uri), null, null)
                }
            }
            Intent.ACTION_SEND, Intent.ACTION_SEND_MULTIPLE -> copiar(
                archivosDe(intent),
                intent.getCharSequenceExtra(Intent.EXTRA_SUBJECT)?.toString(),
                intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString(),
            )
        }
    }

    @Suppress("DEPRECATION")
    private fun archivosDe(intent: Intent): List<Uri> {
        val nuevo = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
        val clave = Intent.EXTRA_STREAM
        if (intent.action == Intent.ACTION_SEND_MULTIPLE) {
            val varios = if (nuevo) {
                intent.getParcelableArrayListExtra(clave, Uri::class.java)
            } else {
                intent.getParcelableArrayListExtra<Uri>(clave)
            }
            return varios.orEmpty().filterNotNull()
        }
        val uno = if (nuevo) {
            intent.getParcelableExtra(clave, Uri::class.java)
        } else {
            intent.getParcelableExtra<Uri>(clave)
        }
        return listOfNotNull(uno)
    }

    /** El permiso para leerlos dura poco: se copian a la caché propia. */
    private fun copiar(uris: List<Uri>, titulo: String?, texto: String?) {
        copias.execute {
            var fallidos = 0
            val archivos = uris.mapNotNull { uri ->
                try {
                    copia(uri)
                } catch (_: IOException) {
                    fallidos++
                    null
                } catch (_: SecurityException) {
                    fallidos++
                    null
                }
            }
            entregar(
                mapOf(
                    "titulo" to titulo,
                    "texto" to texto,
                    "archivos" to archivos,
                    "fallidos" to fallidos,
                ),
            )
        }
    }

    private fun copia(uri: Uri): Map<String, String> {
        // Una ruta `file:` o un proveedor de la propia aplicación harían leer a
        // Notekat sus archivos privados por encargo de otra.
        if (uri.scheme != ContentResolver.SCHEME_CONTENT ||
            uri.authority.orEmpty().startsWith(contexto.packageName)
        ) {
            throw IOException("Origen no admitido")
        }
        val nombre = nombreDe(uri)
        val carpeta = File(contexto.cacheDir, "entrada/${UUID.randomUUID()}")
        if (!carpeta.mkdirs()) throw IOException("Sin sitio en la caché")
        val destino = File(carpeta, nombre)
        try {
            val origen = contexto.contentResolver.openInputStream(uri)
                ?: throw IOException("Sin contenido")
            origen.use { entrada ->
                destino.outputStream().use { salida ->
                    val bloque = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val leidos = entrada.read(bloque)
                        if (leidos < 0) break
                        total += leidos
                        if (total > MAXIMO_BYTES) throw IOException("Demasiado grande")
                        salida.write(bloque, 0, leidos)
                    }
                }
            }
        } catch (error: Exception) {
            carpeta.deleteRecursively()
            throw if (error is SecurityException) error else IOException(error)
        }
        return mapOf("ruta" to destino.path, "nombre" to nombre)
    }

    /** El nombre lo da la otra aplicación: no puede salirse de la carpeta. */
    private fun nombreDe(uri: Uri): String {
        val dado = try {
            contexto.contentResolver.query(
                uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null,
            )?.use { if (it.moveToFirst()) it.getString(0) else null }
        } catch (_: Exception) {
            null
        }
        val limpio = (dado ?: uri.lastPathSegment.orEmpty())
            .substringAfterLast('/')
            .replace(Regex("[\\\\\\p{Cntrl}]"), "_")
            .trim()
        var util = if (limpio.isEmpty() || limpio.all { it == '.' }) "archivo" else limpio
        val tipo = contexto.contentResolver.getType(uri).orEmpty()
        if ('.' !in util && tipo in TIPOS_MARKDOWN) util += ".md"
        if (util.length <= 120) return util
        val extension = util.substringAfterLast('.', "").take(12)
        return util.take(100) + if (extension.isEmpty()) "" else ".$extension"
    }

    private fun entregar(dato: Map<String, Any?>) = principal.post {
        pendientes.add(dato)
        canal?.invokeMethod("llega", null)
    }

    companion object {
        const val CANAL = "notekat/entrada"
        private val TIPOS_MARKDOWN = setOf("text/markdown", "text/x-markdown")
        private const val MAXIMO_BYTES = 100L * 1024 * 1024
    }
}
