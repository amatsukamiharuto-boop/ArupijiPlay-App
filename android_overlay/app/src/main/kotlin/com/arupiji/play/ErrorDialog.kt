package com.arupiji.play

import android.app.Activity
import android.app.AlertDialog
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.text.SpannableString
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.StyleSpan
import android.util.TypedValue
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast

/** Kotak error bertema gelap. Baris error merah, baris kode ArupijiPlay oranye, sisanya abu kebiruan. */
object ErrorDialog {
    private val BG = Color.parseColor("#14181F")
    private val RED = Color.parseColor("#FF8A80")
    private val ORANGE = Color.parseColor("#F2A65A")
    private val GRAY = Color.parseColor("#8FA0B2")
    private val TEXT = Color.parseColor("#C9D6E2")
    private val BLUE = Color.parseColor("#5BB8F0")

    private fun paint(sb: SpannableStringBuilder, start: Int, end: Int, color: Int, bold: Boolean) {
        sb.setSpan(ForegroundColorSpan(color), start, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        if (bold) sb.setSpan(StyleSpan(Typeface.BOLD), start, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    }

    fun render(trace: String): CharSequence {
        val sb = SpannableStringBuilder()
        trace.lines().forEachIndexed { i, line ->
            val start = sb.length
            sb.append(line).append('\n')
            val end = sb.length
            when {
                i == 0 || line.startsWith("Caused by") -> paint(sb, start, end, RED, true)
                line.contains("com.arupiji") -> paint(sb, start, end, ORANGE, true)
                else -> paint(sb, start, end, GRAY, false)
            }
        }
        return sb
    }

    /** Judul dari pemanggil ditulis bahasa Indonesia, di sini diterjemahkan sesuai bahasa app. */
    private fun localTitle(title: String): String = when (title) {
        "Game gagal dibuka" -> L.t(title, "Could not open the game")
        "Game berhenti" -> L.t(title, "The game stopped")
        "Game berhenti karena error" -> L.t(title, "The game stopped because of an error")
        else -> title
    }

    fun show(activity: Activity, title: String, trace: String, onClose: (() -> Unit)? = null) {
        if (activity.isFinishing) return

        val hint = TextView(activity).apply {
            text = L.t(
                "Salin laporan ini, lalu kirim lewat Lapor Bug di Pengaturan > Lainnya.",
                "Copy this report, then send it through Report a Bug in Settings > More."
            )
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
            setTextColor(TEXT)
            setPadding(40, 20, 40, 8)
        }
        val tv = TextView(activity).apply {
            text = render(trace)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
            typeface = Typeface.MONOSPACE
            setPadding(40, 16, 40, 24)
            setTextColor(GRAY)
            setTextIsSelectable(true)
        }
        val sv = ScrollView(activity).apply { addView(tv) }
        val box = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(BG)
            addView(hint)
            addView(sv, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
        }
        val titleSpan = SpannableString(localTitle(title)).apply {
            setSpan(ForegroundColorSpan(RED), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            setSpan(StyleSpan(Typeface.BOLD), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }

        val dlg = AlertDialog.Builder(activity, android.R.style.Theme_DeviceDefault_Dialog_Alert)
            .setTitle(titleSpan)
            .setView(box)
            .setPositiveButton(L.t("Tutup", "Close")) { _, _ -> onClose?.invoke() }
            .setNeutralButton(L.t("Salin", "Copy"), null)
            .setCancelable(false)
            .create()
        dlg.show()
        dlg.window?.setBackgroundDrawable(android.graphics.drawable.ColorDrawable(BG))
        dlg.getButton(AlertDialog.BUTTON_POSITIVE).setTextColor(BLUE)
        dlg.getButton(AlertDialog.BUTTON_NEUTRAL).setTextColor(BLUE)
        // dipasang setelah show() supaya dialog tidak menutup saat Salin ditekan
        dlg.getButton(AlertDialog.BUTTON_NEUTRAL).setOnClickListener {
            val cm = activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            cm.setPrimaryClip(ClipData.newPlainText("error", trace))
            Toast.makeText(activity, L.t("Error disalin", "Error copied"), Toast.LENGTH_SHORT).show()
        }
    }
}
