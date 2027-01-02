package io.github.ccch1mneyyy.dsh_app.voice

import org.json.JSONArray
import org.json.JSONObject

/**
 * Assembles the text shown for TinyASR's JSON events: committed words plus the
 * current partial ("open" + "tail"). A word with `join=true` attaches to the
 * previous word without a space (Chinese, line breaks); others get a space.
 */
class TinyAsrText {
    private data class Word(val text: String, val join: Boolean)

    private val committed = ArrayList<Word>()
    private var partial: List<Word> = emptyList()

    var display: String = ""
        private set

    fun process(json: String?) {
        if (json.isNullOrBlank()) return
        val events = JSONArray(json)
        for (i in 0 until events.length()) {
            val event = events.optJSONObject(i) ?: continue
            when (event.optString("type")) {
                "commit" -> collect(event.optJSONArray("words"), committed)
                "replace" -> {
                    committed.clear()
                    collect(event.optJSONArray("words"), committed)
                }
                "partial" -> {
                    val words = ArrayList<Word>()
                    collect(event.optJSONArray("open"), words)
                    collect(event.optJSONArray("tail"), words)
                    partial = words
                }
            }
        }
        display = join(committed + partial)
    }

    /** The final text after [process] of the finish events (partials dropped). */
    fun final(): String = join(committed).trim()

    private fun collect(words: JSONArray?, out: MutableList<Word>) {
        if (words == null) return
        for (i in 0 until words.length()) {
            val word: JSONObject = words.optJSONObject(i) ?: continue
            val text = word.optString("text")
            if (text.isEmpty()) continue
            out.add(Word(text, word.optBoolean("join", false)))
        }
    }

    private companion object {
        fun join(words: List<Word>): String {
            val text = StringBuilder()
            for (word in words) {
                if (text.isNotEmpty() && !word.join) text.append(' ')
                text.append(word.text)
            }
            return text.toString()
        }
    }
}
