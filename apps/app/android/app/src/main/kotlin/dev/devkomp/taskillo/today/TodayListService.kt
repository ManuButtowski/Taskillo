// Las filas de la lista del widget, leídas de la instantánea. Solo en Android 11 o
// anterior: desde Android 12 viajan dentro del widget (ver [TodayRefresh]).
package dev.devkomp.taskillo.today

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.widget.RemoteViewsService

class TodayListService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory =
        TodayListFactory(
            applicationContext,
            intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID),
        )
}

private class TodayListFactory(private val context: Context, private val widgetId: Int) :
    RemoteViewsService.RemoteViewsFactory {
    private var items: List<TodayItem> = emptyList()
    private var generation = ""

    override fun onCreate() = Unit

    override fun onDataSetChanged() {
        val day = TodayStore.view(context) as? TodayView.Day
        items = day?.items.orEmpty()
        generation = day?.generation.orEmpty()
    }

    override fun onDestroy() {
        items = emptyList()
    }

    override fun getCount() = items.size

    override fun getViewAt(position: Int): RemoteViews? {
        // El sistema puede pedir una fila que acaba de desaparecer.
        val item = items.getOrNull(position) ?: return null
        return TodayRows.row(context, item, generation, narrow())
    }

    private fun narrow(): Boolean {
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) return false
        val options = AppWidgetManager.getInstance(context).getAppWidgetOptions(widgetId)
        return TodayLayoutRules.isNarrow(options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0))
    }

    override fun getLoadingView(): RemoteViews? = null

    override fun getViewTypeCount() = TodayRows.VIEW_TYPES

    override fun getItemId(position: Int): Long =
        items.getOrNull(position)?.let(TodayRows::id) ?: position.toLong()

    override fun hasStableIds() = true
}
