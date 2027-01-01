package io.github.aleixenandros.notekat

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private lateinit var entrada: EntradaExterna

    override fun onCreate(savedInstanceState: Bundle?) {
        entrada = EntradaExterna(applicationContext)
        // Al recrearse, el sistema vuelve a dar el intent con el que se abrió.
        if (savedInstanceState == null) recibir(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        entrada.canal = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EntradaExterna.CANAL,
        )
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            WidgetNotas.CANAL,
        ).setMethodCallHandler { llamada, respuesta ->
            val datos = llamada.arguments
            if (llamada.method == "mostrar" && datos is String) {
                WidgetNotas.mostrar(applicationContext, datos)
                respuesta.success(null)
            } else {
                respuesta.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        recibir(intent)
    }

    override fun onDestroy() {
        entrada.canal = null
        super.onDestroy()
    }

    /** Abierta desde Recientes, lo que se compartió entonces ya se atendió. */
    private fun recibir(intent: Intent?) {
        if (intent == null) return
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        entrada.recibir(intent)
    }
}
