package com.arupiji.play

import java.io.IOException

/** Terjemahan tulisan di dalam gambar. Bisa dibatasi ke gambar tertentu supaya hemat kuota. */
class ImageTranslator(private val store: StudioStore) {

    fun translate(
        gameId: String, ai: AiClient, lang: String, files: List<String>, force: Boolean,
        progress: (Int, Int, String) -> Unit
    ): String {
        if (!ai.ready()) {
            throw IllegalStateException(
                L.t("Layanan terjemahan belum diaktifkan di versi app ini.", "The translation service is not enabled in this app version.")
            )
        }
        val pending = store.pendingRegionsOf(gameId, files, force)
        if (pending.isEmpty()) {
            return L.t("Tidak ada teks gambar yang perlu diterjemahkan.", "No image text needs translating.")
        }

        val unique = LinkedHashMap<String, MutableList<StudioStore.Region>>()
        for (r in pending) unique.getOrPut(r.original) { ArrayList() }.add(r)
        val originals = unique.keys.toList()

        val sys = """You translate text found inside game images (title screens, menus, posters) into $lang.
The user sends a JSON array of short texts. Reply with ONLY a JSON array of the same length and order.
Make each one sound like official game UI text in $lang, natural and not word by word.
Keep each translation short so it fits the same space. Keep names recognizable. No notes, no quotation marks."""
        val one = "Translate this game image text into $lang. Natural, short, like official game UI text. Reply with the translation only."

        var done = 0
        try {
            for (chunk in originals.chunked(30)) {
                if (StudioRunner.cancelled()) return L.t("Dibatalkan.", "Cancelled.")
                progress(done, pending.size, L.t("Menerjemahkan teks gambar ($done/${pending.size})", "Translating image text ($done/${pending.size})"))
                val out = AiBatch.translate(ai, sys, one, chunk.map { AiBatch.Item(it) })
                chunk.forEachIndexed { k, orig ->
                    for (r in unique[orig] ?: emptyList<StudioStore.Region>()) {
                        if (out[k].isNotBlank()) store.setRegionTranslated(r.id, out[k])
                        done++
                    }
                }
            }
        } catch (e: IOException) {
            throw IllegalStateException(
                L.t(
                    "Layanan terjemahan bermasalah (${e.message}). Bagian yang sudah selesai tetap tersimpan.",
                    "The translation service had a problem (${e.message}). Finished parts are saved."
                )
            )
        }
        progress(pending.size, pending.size, L.t("Selesai", "Done"))
        return L.t(
            "Selesai menerjemahkan ${pending.size} teks gambar. Buka satu gambar untuk memeriksa, lalu tekan Terapkan gambar.",
            "Finished translating ${pending.size} image texts. Open an image to check it, then tap Apply images."
        )
    }
}
