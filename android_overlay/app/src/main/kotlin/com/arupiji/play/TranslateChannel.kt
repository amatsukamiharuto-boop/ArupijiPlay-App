package com.arupiji.play

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import java.io.File
import java.util.concurrent.Executors

/**
 * Jalur dari Flutter ke fitur terjemahan bertahap. Status dan pembatalan tetap memakai jalur
 * "arupiji/studio" yang sudah ada (StudioRunner), jadi layar lama dan baru memakai status yang sama.
 */
object TranslateChannel {
    private val worker = Executors.newSingleThreadExecutor()
    private val ui = Handler(Looper.getMainLooper())

    fun register(messenger: BinaryMessenger, ctx: Context) {
        MethodChannel(messenger, "arupiji/translate").setMethodCallHandler { call, result -> handle(ctx, call, result) }
    }

    private fun Map<*, *>.s(k: String): String = (this[k] as? String) ?: ""
    private fun Map<*, *>.i(k: String, d: Int = 0): Int = (this[k] as? Number)?.toInt() ?: d
    private fun Map<*, *>.b(k: String): Boolean = (this[k] as? Boolean) ?: false
    private fun Map<*, *>.l(k: String): List<String> = (this[k] as? List<*>)?.map { it.toString() } ?: emptyList()

    private fun <T> background(ctx: Context, result: MethodChannel.Result, block: () -> T) {
        worker.execute {
            try {
                val r = block()
                ui.post { result.success(r) }
            } catch (e: Throwable) {
                DebugLog.add(ctx, "E", "Translate", e.stackTraceToString())
                ui.post { result.error("failed", e.message ?: e.toString(), null) }
            }
        }
    }

    private fun start(
        ctx: Context, result: MethodChannel.Result, name: String,
        block: ((Int, Int, String) -> Unit) -> String
    ) {
        try {
            StudioRunner.start(ctx, name, block)
            result.success(true)
        } catch (e: IllegalStateException) {
            result.error("busy", e.message, null)
        }
    }

    private fun handle(ctx: Context, call: MethodCall, result: MethodChannel.Result) {
        val a = (call.arguments as? Map<*, *>) ?: emptyMap<String, Any?>()
        a.s("appLang").takeIf { it.isNotEmpty() }?.let { L.en = it == "en" }
        val store = StudioStore.get(ctx)
        val gid = a.s("gameId")

        when (call.method) {
            // statistik per file untuk layar pilih bagian, lengkap dengan nama peta
            "fileStats" -> {
                val dir = File(a.s("path"))
                background(ctx, result) {
                    val labels = mapNames(dir)
                    store.fileStats(gid).map { m ->
                        val file = m["file"] as String
                        val id = Regex("Map(\\d+)\\.json").matchEntire(file)?.groupValues?.get(1)?.toIntOrNull()
                        val label = if (id != null) (labels[id] ?: "") else ""
                        m + ("label" to label)
                    }
                }
            }
            "list" -> background(ctx, result) {
                store.listRows(gid, a.l("kinds"), a.s("query"), a.i("offset"), a.i("limit", 40), a.b("onlyDone"))
            }
            "translateText" -> {
                val ai = AiClient(a.s("apiKey"), a.s("baseUrl"), a.s("model"))
                val lang = a.s("lang").ifEmpty { "Indonesian" }
                val files = a.l("files")
                val force = a.b("force")
                val gloss = a.s("glossary")
                start(ctx, result, L.t("Terjemahkan teks", "Translate text")) { p ->
                    TextTranslator(store).translate(gid, ai, lang, gloss, files, force, p)
                }
            }
            "translateImages" -> {
                val ai = AiClient(a.s("apiKey"), a.s("baseUrl"), a.s("model"))
                val lang = a.s("lang").ifEmpty { "Indonesian" }
                val files = a.l("files")
                val force = a.b("force")
                start(ctx, result, L.t("Terjemahkan teks gambar", "Translate image text")) { p ->
                    ImageTranslator(store).translate(gid, ai, lang, files, force, p)
                }
            }
            else -> result.notImplemented()
        }
    }

    /** Nama peta dari MapInfos.json, dipakai sebagai label di daftar pilihan. */
    private fun mapNames(gameDir: File): Map<Int, String> {
        val out = HashMap<Int, String>()
        for (dir in listOf("data_orig", "data")) {
            val f = File(gameDir, "$dir/MapInfos.json")
            if (!f.exists()) continue
            try {
                val arr = JSONArray(f.readText().removePrefix("\uFEFF").trimStart())
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    out[o.optInt("id")] = if (o.isNull("name")) "" else o.optString("name", "")
                }
                if (out.isNotEmpty()) break
            } catch (_: Exception) {
            }
        }
        return out
    }
}
