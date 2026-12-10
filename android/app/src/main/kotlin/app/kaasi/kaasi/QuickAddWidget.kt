package app.kaasi.kaasi

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.widget.RemoteViews

/** Home-screen widget: Expense, Income and Transfer. */
class QuickAddWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val views = RemoteViews(context.packageName, R.layout.kaasi_widget).apply {
            setOnClickPendingIntent(R.id.add_expense, QuickAddActivity.pending(context, 201, "expense"))
            setOnClickPendingIntent(R.id.add_income, QuickAddActivity.pending(context, 202, "income"))
            setOnClickPendingIntent(R.id.add_transfer, QuickAddActivity.pending(context, 203, "transfer"))
        }
        for (id in ids) manager.updateAppWidget(id, views)
        QuickAddActivity.warm(context)  // So the first tap is quick too.
    }
}
