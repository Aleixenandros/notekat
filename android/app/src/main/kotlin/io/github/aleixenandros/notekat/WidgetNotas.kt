package io.github.aleixenandros.notekat

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.text.format.DateUtils
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/**
 * Widget de inicio. En una fila, dos botones: nota nueva y nota de hoy. Más
 * alto, enseña debajo los próximos recordatorios y las últimas notas.
 */
class WidgetNotas : AppWidgetProvider() {
    override fun onUpdate(
        contexto: Context,
        gestor: AppWidgetManager,
        ids: IntArray,
    ) = pintarTodos(contexto, gestor, ids)

    override fun onAppWidgetOptionsChanged(
        contexto: Context,
        gestor: AppWidgetManager,
        id: Int,
        opciones: Bundle,
    ) = pintar(contexto, gestor, id, opciones)

    companion object {
        const val CANAL = "notekat/widget"
        private const val GUARDADO = "widget"
        private const val DATOS = "datos"

        /** Lo que envía Notekat: se guarda para cuando no esté abierta. */
        fun mostrar(contexto: Context, datos: String) {
            contexto.getSharedPreferences(GUARDADO, Context.MODE_PRIVATE)
                .edit().putString(DATOS, datos).apply()
            val gestor = AppWidgetManager.getInstance(contexto) ?: return
            val ids = gestor.getAppWidgetIds(
                ComponentName(contexto, WidgetNotas::class.java),
            )
            pintarTodos(contexto, gestor, ids, datos)
        }

        private fun pintarTodos(
            contexto: Context,
            gestor: AppWidgetManager,
            ids: IntArray,
            datos: String? = guardado(contexto),
        ) {
            ids.forEach { pintar(contexto, gestor, it, gestor.getAppWidgetOptions(it), datos) }
            if (ids.isNotEmpty()) repintarLuego(contexto, ids, datos)
        }

        private fun guardado(contexto: Context) = contexto
            .getSharedPreferences(GUARDADO, Context.MODE_PRIVATE)
            .getString(DATOS, null)

        /**
         * Cuando pase el primer recordatorio, deja de ser próximo: en punto si
         * se permiten alarmas exactas y, si no, en el cuarto de hora siguiente.
         * Sin despertar el teléfono: basta con que esté al día al mirarlo.
         */
        private fun repintarLuego(contexto: Context, ids: IntArray, datos: String?) {
            val alarmas = contexto.getSystemService(AlarmManager::class.java) ?: return
            val aviso = PendingIntent.getBroadcast(
                contexto,
                0,
                Intent(contexto, WidgetNotas::class.java)
                    .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val primero = leer(datos).first.minOfOrNull { it.getLong("cuando") }
            val exacta = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                alarmas.canScheduleExactAlarms()
            if (primero == null) {
                alarmas.cancel(aviso)
            } else if (exacta) {
                alarmas.setExact(AlarmManager.RTC, primero, aviso)
            } else {
                alarmas.setWindow(
                    AlarmManager.RTC,
                    primero,
                    AlarmManager.INTERVAL_FIFTEEN_MINUTES,
                    aviso,
                )
            }
        }

        private fun pintar(
            contexto: Context,
            gestor: AppWidgetManager,
            id: Int,
            opciones: Bundle,
            datos: String? = guardado(contexto),
        ) {
            val (recordatorios, notas) = leer(datos)
            // Con el teléfono tumbado mide el mínimo de alto; de pie, el máximo.
            val tumbado = opciones.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
            val depie = opciones.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
            gestor.updateAppWidget(
                id,
                RemoteViews(
                    vista(contexto, tumbado, recordatorios, notas),
                    vista(contexto, depie, recordatorios, notas),
                ),
            )
        }

        private fun leer(datos: String?): Pair<List<JSONObject>, List<JSONObject>> {
            fun lista(filas: JSONArray?) =
                List(filas?.length() ?: 0) { filas!!.getJSONObject(it) }
            return try {
                val todo = JSONObject(datos ?: "{}")
                val ahora = System.currentTimeMillis()
                Pair(
                    // Los que han pasado desde la última vez ya no son próximos.
                    lista(todo.optJSONArray("recordatorios"))
                        .filter { it.getLong("cuando") > ahora },
                    lista(todo.optJSONArray("notas")),
                )
            } catch (_: JSONException) {
                Pair(emptyList(), emptyList())
            }
        }

        private fun vista(
            contexto: Context,
            alto: Int,
            recordatorios: List<JSONObject>,
            notas: List<JSONObject>,
        ): RemoteViews {
            // Lo que ocupan las filas crece con la letra del sistema.
            val letra = contexto.resources.configuration.fontScale
            val fila = maxOf(40f, 20 * letra + 16)
            val apartado = 18 * letra + 10
            val libre = alto - 66
            val entera = libre >= apartado + fila
            val vista = RemoteViews(
                contexto.packageName,
                if (entera) R.layout.widget_contenido else R.layout.widget_notas,
            )
            vista.setOnClickPendingIntent(R.id.widget_nueva, abrir(contexto, "notekat://nueva"))
            vista.setOnClickPendingIntent(R.id.widget_hoy, abrir(contexto, "notekat://hoy"))
            if (!entera) return vista

            vista.removeAllViews(R.id.widget_lista)
            val juntos = ((libre - 2 * apartado) / fila).toInt()
            val (cuantos, cuantas) = when {
                recordatorios.isEmpty() -> 0 to ((libre - apartado) / fila).toInt()
                notas.isEmpty() || juntos < 2 ->
                    ((libre - apartado) / fila).toInt() to 0
                else -> {
                    val cuantos = minOf(
                        recordatorios.size,
                        juntos - minOf(notas.size, juntos / 2),
                    )
                    cuantos to juntos - cuantos
                }
            }
            if (cuantos > 0) {
                vista.addView(
                    R.id.widget_lista,
                    apartado(contexto, R.string.widget_recordatorios),
                )
                recordatorios.take(cuantos).forEach {
                    vista.addView(
                        R.id.widget_lista,
                        fila(contexto, it, cuando(contexto, it.getLong("cuando"))),
                    )
                }
            }
            if (cuantas > 0 && notas.isNotEmpty()) {
                vista.addView(
                    R.id.widget_lista,
                    apartado(contexto, R.string.widget_recientes),
                )
                notas.take(cuantas).forEach {
                    vista.addView(R.id.widget_lista, fila(contexto, it, null))
                }
            }
            vista.setViewVisibility(
                R.id.widget_vacio,
                if (recordatorios.isEmpty() && notas.isEmpty()) View.VISIBLE else View.GONE,
            )
            return vista
        }

        private fun apartado(contexto: Context, texto: Int) =
            RemoteViews(contexto.packageName, R.layout.widget_apartado).apply {
                setTextViewText(R.id.widget_apartado, contexto.getString(texto))
            }

        private fun fila(contexto: Context, dato: JSONObject, detalle: String?) =
            RemoteViews(contexto.packageName, R.layout.widget_fila).apply {
                setTextViewText(R.id.widget_titulo, dato.optString("titulo"))
                setTextViewText(R.id.widget_detalle, detalle ?: "")
                setViewVisibility(
                    R.id.widget_detalle,
                    if (detalle == null) View.GONE else View.VISIBLE,
                )
                setImageViewResource(
                    R.id.widget_icono,
                    if (detalle == null) R.drawable.ic_widget_nota else R.drawable.ic_widget_aviso,
                )
                setOnClickPendingIntent(
                    R.id.widget_fila,
                    abrir(contexto, dato.optString("enlace")),
                )
            }

        /** Hoy, solo la hora; otro día, también la fecha. */
        private fun cuando(contexto: Context, momento: Long): String {
            val hora = DateUtils.FORMAT_SHOW_TIME or DateUtils.FORMAT_24HOUR
            return DateUtils.formatDateTime(
                contexto,
                momento,
                if (DateUtils.isToday(momento)) {
                    hora
                } else {
                    hora or DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_ABBREV_ALL
                },
            )
        }

        private fun abrir(contexto: Context, enlace: String): PendingIntent {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(enlace))
                .setClass(contexto, RecibirActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            return PendingIntent.getActivity(
                contexto, 0, intent, PendingIntent.FLAG_IMMUTABLE,
            )
        }
    }
}
