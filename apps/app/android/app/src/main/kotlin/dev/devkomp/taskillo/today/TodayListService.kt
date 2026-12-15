// Las filas de la lista del widget, leídas de la instantánea.
package dev.devkomp.taskillo.today

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import dev.devkomp.taskillo.R

class TodayListService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory =
        TodayListFactory(applicationContext)
}

private class TodayListFactory(private val context: Context) :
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
        val row = RemoteViews(context.packageName, R.layout.today_row)
        row.setTextViewText(R.id.today_task_title, item.title)
        row.setTextViewText(R.id.today_time, item.startTime.orEmpty())
        row.setViewVisibility(
            R.id.today_time,
            if (item.startTime == null) View.GONE else View.VISIBLE,
        )
        row.setInt(R.id.today_bar, "setColorFilter", colorOf(item.colorHex))
        row.setContentDescription(R.id.today_check, TodayTexts.complete(item.title))
        row.setOnClickFillInIntent(
            R.id.today_check,
            TodayActionReceiver.completeExtras(Intent(), item, generation),
        )
        row.setOnClickFillInIntent(
            R.id.today_open,
            TodayActionReceiver.openExtras(Intent(), item),
        )
        return row
    }

    private fun colorOf(hex: String?): Int {
        val neutral = context.getColor(R.color.today_no_group)
        if (hex == null) return neutral
        return try {
            Color.parseColor(hex)
        } catch (e: IllegalArgumentException) {
            neutral
        }
    }

    override fun getLoadingView(): RemoteViews? = null

    override fun getViewTypeCount() = 1

    override fun getItemId(position: Int): Long =
        items.getOrNull(position)
            ?.let { TodayModel.key(it.taskId, it.occurrenceDate).hashCode().toLong() }
            ?: position.toLong()

    override fun hasStableIds() = true
}
