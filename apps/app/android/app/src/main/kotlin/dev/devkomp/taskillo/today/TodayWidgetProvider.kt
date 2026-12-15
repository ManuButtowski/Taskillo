// El widget de hoy. Dart le pide repintarse con `HomeWidget.updateWidget`, que
// llega aquí aunque no haya ningún widget colocado.
package dev.devkomp.taskillo.today

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Bundle
import es.antonborri.home_widget.HomeWidgetProvider

class TodayWidgetProvider : HomeWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == AppWidgetManager.ACTION_APPWIDGET_UPDATE) {
            TodayRefresh.all(context)
        }
    }

    /** Al cambiar el tamaño se repinta: la fila estrecha y la fecha dependen del ancho. */
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        TodayRefresh.all(context)
    }

    /** Se pinta en [onReceive], que también corre sin widgets. */
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) = Unit
}
