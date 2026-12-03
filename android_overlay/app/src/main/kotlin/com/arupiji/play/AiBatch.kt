package com.arupiji.play

import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException

/**
 * Kirim banyak teks ke AI sekaligus. Kalau balasan rusak, daftar dibagi dua lalu diulang.
 * Cara ini jauh lebih hemat kuota daripada mengulang satu per satu.
 */
object AiBatch {
    /** [ctx] adalah keterangan tambahan (misalnya siapa yang bicara). Tidak ikut diterjemahkan. */
    class Item(val text: String, val ctx: String = "")

    fun translate(ai: AiClient, system: String, single: String, items: List<Item>): List<String> {
        if (items.isEmpty()) return emptyList()
        if (items.size == 1) return listOf(one(ai, single, items[0]))
        return try {
            parse(ai.retry { ai.chat(system, input(items)) }, items.size)
        } catch (e: IOException) {
            throw e
        } catch (e: Exception) {
            val mid = items.size / 2
            translate(ai, system, single, items.subList(0, mid)) +
                translate(ai, system, single, items.subList(mid, items.size))
        }
    }

    private fun one(ai: AiClient, single: String, item: Item): String {
        val user = if (item.ctx.isBlank()) item.text else "[Speaker: ${item.ctx}]\n${item.text}"
        return clean(ai.retry { ai.chat(single, user) })
    }

    private fun clean(s: String): String {
        var t = s.trim()
        if (t.startsWith("```")) {
            t = t.removePrefix("```").substringAfter('\n', t).removeSuffix("```").trim()
        }
        return t
    }

    private fun input(items: List<Item>): String {
        val arr = JSONArray()
        for (x in items) {
            if (x.ctx.isBlank()) arr.put(x.text) else arr.put(JSONObject().put("t", x.text).put("c", x.ctx))
        }
        return arr.toString()
    }

    private fun parse(content: String, expected: Int): List<String> {
        val s = content.trim()
        val a = s.indexOf('[')
        val b = s.lastIndexOf(']')
        if (a < 0 || b <= a) throw IllegalStateException("bukan array JSON")
        val arr = JSONArray(s.substring(a, b + 1))
        if (arr.length() != expected) throw IllegalStateException("jumlah item beda")
        return List(arr.length()) { i ->
            val v = arr.get(i)
            if (v is JSONObject) v.optString("t") else arr.getString(i)
        }
    }
}
