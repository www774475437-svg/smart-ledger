package PKG

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Color
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

/** The figures the app leaves for the widgets, already in his language. */
fun ledgerData(prefs: SharedPreferences): JSONObject =
    try { JSONObject(prefs.getString("w_json", "{}") ?: "{}") } catch (e: Exception) { JSONObject() }

fun JSONObject.s(k: String, d: String = ""): String = optString(k, d)

abstract class LedgerWidget : HomeWidgetProvider() {
    abstract fun fill(context: Context, v: RemoteViews, d: JSONObject)
    abstract val layout: Int

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        val d = ledgerData(widgetData)
        for (id in appWidgetIds) {
            val v = RemoteViews(context.packageName, layout)
            fill(context, v, d)
            val pi = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("smartledger://open"))
            v.setOnClickPendingIntent(R.id.w_root, pi)
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}

/** What he is owed and what he owes. */
class BalanceWidget : LedgerWidget() {
    override val layout = R.layout.lw_balance
    override fun fill(context: Context, v: RemoteViews, d: JSONObject) {
        v.setTextViewText(R.id.w_title, d.s("l_app", "دفتر الحسابات"))
        v.setTextViewText(R.id.w_a_label, d.s("l_me", "عنده لي"))
        v.setTextViewText(R.id.w_a, d.s("me", "—"))
        v.setTextViewText(R.id.w_b_label, d.s("l_iowe", "عندي له"))
        v.setTextViewText(R.id.w_b, d.s("iowe", "—"))
        v.setTextViewText(R.id.w_sub, d.s("l_net") + " " + d.s("net") + " " + d.s("cur"))
    }
}

/** His boxes: all they hold, and this month's in and out. */
class BoxWidget : LedgerWidget() {
    override val layout = R.layout.lw_box
    override fun fill(context: Context, v: RemoteViews, d: JSONObject) {
        v.setTextViewText(R.id.w_title, d.s("l_box", "مجموع خزائنك"))
        v.setTextViewText(R.id.w_main, d.s("box", "—") + " " + d.s("cur"))
        v.setTextViewText(R.id.w_sub, d.s("l_spent") + " " + d.s("spent") + "   •   " + d.s("l_in") + " " + d.s("in"))
    }
}

abstract class ListWidget : LedgerWidget() {
    override val layout = R.layout.lw_list
    abstract fun rows(d: JSONObject): List<Triple<String, String, Boolean>>
    abstract fun title(d: JSONObject): String
    override fun fill(context: Context, v: RemoteViews, d: JSONObject) {
        v.setTextViewText(R.id.w_title, title(d))
        val r = rows(d)
        val names = intArrayOf(R.id.r0n, R.id.r1n, R.id.r2n)
        val amts = intArrayOf(R.id.r0a, R.id.r1a, R.id.r2a)
        val lines = intArrayOf(R.id.r0, R.id.r1, R.id.r2)
        for (i in 0 until 3) {
            if (i < r.size) {
                v.setViewVisibility(lines[i], View.VISIBLE)
                v.setTextViewText(names[i], r[i].first)
                v.setTextViewText(amts[i], r[i].second)
                v.setTextColor(amts[i], if (r[i].third) Color.parseColor("#FF6B5E") else Color.WHITE)
            } else {
                v.setViewVisibility(lines[i], View.GONE)
            }
        }
        v.setViewVisibility(R.id.w_empty, if (r.isEmpty()) View.VISIBLE else View.GONE)
        v.setTextViewText(R.id.w_empty, d.s("l_none", "لا شيء الآن"))
    }
}

/** The coming dues, nearest first, late ones in red. */
class DuesWidget : ListWidget() {
    override fun title(d: JSONObject) = d.s("l_due", "المستحقات القادمة")
    override fun rows(d: JSONObject): List<Triple<String, String, Boolean>> {
        val n = d.s("due_n", "0").toIntOrNull() ?: 0
        return (0 until minOf(n, 3)).map {
            val amt = d.s("due${it}_amt")
            Triple(d.s("due${it}_name"), (if (amt.isEmpty()) "" else "$amt  •  ") + d.s("due${it}_when"), d.s("due${it}_late") == "1")
        }
    }
}

/** The biggest amounts owed to him. */
class TopWidget : ListWidget() {
    override fun title(d: JSONObject) = d.s("l_top", "أكبر المبالغ التي لك")
    override fun rows(d: JSONObject): List<Triple<String, String, Boolean>> {
        val n = d.s("top_n", "0").toIntOrNull() ?: 0
        return (0 until minOf(n, 3)).map { Triple(d.s("top${it}_name"), d.s("top${it}_amt") + " " + d.s("cur"), false) }
    }
}
