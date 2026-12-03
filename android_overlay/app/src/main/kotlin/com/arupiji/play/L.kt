package com.arupiji.play

/** Bahasa pesan dari sisi native. Diatur dari Flutter setiap kali fitur terjemahan dipanggil. */
object L {
    @Volatile
    var en = false

    fun t(id: String, english: String): String = if (en) english else id
}
