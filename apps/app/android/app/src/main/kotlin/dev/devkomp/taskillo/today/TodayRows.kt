// Las filas de la lista del widget. Las comparten los dos caminos: las filas que
// viajan dentro del propio widget (Android 12 o posterior, [TodayRefresh]) y las
// que sirve [TodayListService] (Android 11 o anterior).
package dev.devkomp.taskillo.today

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import androidx.annotation.RequiresApi
import dev.devkomp.taskillo.R

object TodayRows {
    /** La fila normal y la estrecha. */
    const val VIEW_TYPES = 2

    /** Estable mientras la ocurrencia siga en la lista. */
    fun id(item: TodayItem): Long =
        TodayModel.key(item.taskId, item.occurrenceDate).hashCode().toLong()

    fun row(context: Context, item: TodayItem, generation: String, narrow: Boolean): RemoteViews {
        val layout = if (narrow) R.layout.today_row_narrow else R.layout.today_row
        val row = RemoteViews(context.packageName, layout)
        row.setTextViewText(R.id.today_task_title, item.title)
        row.setTextViewText(R.id.today_time, item.startTime.orEmpty())
        row.setViewVisibility(
            R.id.today_time,
            if (item.startTime == null) View.GONE else View.VISIBLE,
        )
        row.setInt(R.id.today_bar, "setColorFilter", colorOf(context, item.colorHex))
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

    /** Las primeras [TodayLayoutRules.MAX_ROWS]; al completar entran las siguientes. */
    @RequiresApi(Build.VERSION_CODES.S)
    fun collection(
        context: Context,
        items: List<TodayItem>,
        generation: String,
        narrow: Boolean,
    ): RemoteViews.RemoteCollectionItems {
        val builder = RemoteViews.RemoteCollectionItems.Builder()
            .setHasStableIds(true)
            .setViewTypeCount(VIEW_TYPES)
        for (item in items.take(TodayLayoutRules.MAX_ROWS)) {
            builder.addItem(id(item), row(context, item, generation, narrow))
        }
        return builder.build()
    }

    private fun colorOf(context: Context, hex: String?): Int {
        val neutral = context.getColor(R.color.today_no_group)
        if (hex == null) return neutral
        return try {
            Color.parseColor(hex)
        } catch (e: IllegalArgumentException) {
            neutral
        }
    }
}
