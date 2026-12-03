package com.arupiji.play

import android.database.Cursor

// Tambahan untuk StudioStore: statistik per file dan pencarian per file.
// Ditaruh di file terpisah supaya StudioStore.kt yang sudah jalan tidak perlu diubah.

private const val ROW_COLS = "id, file, locator, kind, original, translated, edited, extra"
private const val REG_COLS = "id, file, x, y, w, h, original, translated, edited, bg, fg"

private fun Cursor.toRow() = StudioStore.Row(
    getLong(0), getString(1), getString(2), getString(3),
    getString(4), getString(5), getInt(6) == 1, getString(7)
)

private fun Cursor.toRegion() = StudioStore.Region(
    getLong(0), getString(1), getInt(2), getInt(3), getInt(4), getInt(5),
    getString(6), getString(7), getInt(8) == 1, getInt(9), getInt(10)
)

private fun quoted(kinds: List<String>) = kinds.joinToString(",") { "'" + it.replace("'", "") + "'" }

/** Per file: jumlah teks, yang sudah diterjemahkan, yang masih menunggu, dan jumlah karakter yang menunggu. */
fun StudioStore.fileStats(gameId: String): List<Map<String, Any?>> {
    val out = ArrayList<Map<String, Any?>>()
    readableDatabase.rawQuery(
        "SELECT file, COUNT(*), " +
            "SUM(CASE WHEN translated <> '' THEN 1 ELSE 0 END), " +
            "SUM(CASE WHEN edited = 0 AND translated = '' THEN 1 ELSE 0 END), " +
            "SUM(CASE WHEN edited = 0 AND translated = '' THEN LENGTH(original) ELSE 0 END) " +
            "FROM strings WHERE game_id = ? GROUP BY file ORDER BY file",
        arrayOf(gameId)
    ).use { c ->
        while (c.moveToNext()) {
            out.add(
                mapOf(
                    "file" to c.getString(0), "count" to c.getInt(1), "done" to c.getInt(2),
                    "pend" to c.getInt(3), "chars" to c.getInt(4)
                )
            )
        }
    }
    return out
}

/** Teks yang belum diterjemahkan dan belum diedit pengguna, hanya dari file yang dipilih. */
fun StudioStore.pendingByFiles(gameId: String, files: List<String>, force: Boolean): List<StudioStore.Row> {
    if (files.isEmpty()) return emptyList()
    val cond = if (force) "edited = 0" else "edited = 0 AND translated = ''"
    val marks = files.joinToString(",") { "?" }
    val args = ArrayList<String>()
    args.add(gameId)
    args.addAll(files)
    val out = ArrayList<StudioStore.Row>()
    readableDatabase.rawQuery(
        "SELECT $ROW_COLS FROM strings WHERE game_id = ? AND file IN ($marks) AND $cond ORDER BY id",
        args.toTypedArray()
    ).use { c -> while (c.moveToNext()) out.add(c.toRow()) }
    return out
}

/** Daftar teks untuk layar edit. [onlyDone] = hanya yang sudah ada terjemahannya. */
fun StudioStore.listRows(
    gameId: String, kinds: List<String>, query: String, offset: Int, limit: Int, onlyDone: Boolean
): List<Map<String, Any?>> {
    val args = ArrayList<String>()
    args.add(gameId)
    var sql = "SELECT $ROW_COLS FROM strings WHERE game_id = ? AND kind IN (${quoted(kinds)})"
    if (onlyDone) sql += " AND translated <> ''"
    if (query.isNotBlank()) {
        sql += " AND (original LIKE ? OR translated LIKE ?)"
        args.add("%$query%")
        args.add("%$query%")
    }
    sql += " ORDER BY id LIMIT $limit OFFSET $offset"
    val out = ArrayList<Map<String, Any?>>()
    readableDatabase.rawQuery(sql, args.toTypedArray()).use { c ->
        while (c.moveToNext()) {
            val r = c.toRow()
            out.add(
                mapOf(
                    "id" to r.id, "file" to r.file, "kind" to r.kind, "original" to r.original,
                    "translated" to r.translated, "edited" to r.edited
                )
            )
        }
    }
    return out
}

/** Teks di gambar yang belum diterjemahkan. Kalau [files] kosong, semua gambar yang sudah dipindai. */
fun StudioStore.pendingRegionsOf(gameId: String, files: List<String>, force: Boolean): List<StudioStore.Region> {
    val cond = if (force) "edited = 0" else "edited = 0 AND translated = ''"
    val args = ArrayList<String>()
    args.add(gameId)
    var filter = ""
    if (files.isNotEmpty()) {
        filter = " AND file IN (" + files.joinToString(",") { "?" } + ")"
        args.addAll(files)
    }
    val out = ArrayList<StudioStore.Region>()
    readableDatabase.rawQuery(
        "SELECT $REG_COLS FROM images WHERE game_id = ? AND $cond$filter ORDER BY id",
        args.toTypedArray()
    ).use { c -> while (c.moveToNext()) out.add(c.toRegion()) }
    return out
}
