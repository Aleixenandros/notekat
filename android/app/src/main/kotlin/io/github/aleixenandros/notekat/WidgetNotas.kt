package io.github.aleixenandros.notekat

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.RemoteViews

/** Widget de inicio con dos botones: nota nueva y nota de hoy. */
class WidgetNotas : AppWidgetProvider() {
    override fun onUpdate(
        contexto: Context,
        gestor: AppWidgetManager,
        ids: IntArray,
    ) {
        val vista = RemoteViews(contexto.packageName, R.layout.widget_notas)
        vista.setOnClickPendingIntent(R.id.widget_nueva, abrir(contexto, "nueva"))
        vista.setOnClickPendingIntent(R.id.widget_hoy, abrir(contexto, "hoy"))
        gestor.updateAppWidget(ids, vista)
    }

    private fun abrir(contexto: Context, accion: String): PendingIntent {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("notekat://$accion"))
            .setClass(contexto, RecibirActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return PendingIntent.getActivity(
            contexto, 0, intent, PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
