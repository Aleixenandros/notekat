package io.github.aleixenandros.notekat

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Puerta de entrada de lo que llega de otras aplicaciones. Lo pasa a la única
 * [MainActivity]: si la abriera la otra aplicación en su propia tarea, habría
 * dos Notekat escribiendo en la misma bóveda.
 */
class RecibirActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val destino = Intent(intent)
        destino.setClass(this, MainActivity::class.java)
        // Solo pasa el permiso de lectura de lo que se ha compartido.
        destino.flags = Intent.FLAG_ACTIVITY_NEW_TASK or
            Intent.FLAG_ACTIVITY_CLEAR_TOP or
            Intent.FLAG_ACTIVITY_SINGLE_TOP or
            (intent.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION)
        try {
            startActivity(destino)
        } catch (_: SecurityException) {
            // Quien comparte no ha dado permiso para leer sus archivos.
            startActivity(
                Intent(this, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
        finish()
    }
}
