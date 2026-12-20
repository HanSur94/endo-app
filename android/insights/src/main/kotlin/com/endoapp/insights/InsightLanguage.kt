// EndoInsights (:insights) — the language the engine writes its own copy in.
//
// The Kotlin mirror of `EndoInsights/Sources/EndoInsights/InsightLanguage.swift` (quick 261212-deu).
// Pure-JVM (no android./androidx.). The engine builds its insight sentences and its series/label names
// itself, so it has to know the language. English is the source language and the default; German is the
// second.
//
// HOW THE LANGUAGE IS CHOSEN
//   • The host app sets `InsightLanguage.appDefault` once at launch (and again when the app locale
//     changes), before it asks for any insight.
//   • `InsightLanguage.withLanguage(InsightLanguage.DE) { … }` scopes a language to one block on the
//     calling thread. Tests use it, so a German test never changes what a parallel English test sees.
//     It is the JVM stand-in for Swift's `InsightLanguage.$override.withValue(.de) { … }`.
//   • `InsightLanguage.current` is what every copy site reads: the override if there is one, else the
//     app default.
//
// WHAT DOES NOT DEPEND ON THE LANGUAGE: which insights exist, their ids, signal keys, confidence, sample
// sizes and points. Only `headline`, `detail` and display names change. The numbers are the same; German
// writes a decimal comma.
package com.endoapp.insights

/** The languages the engine writes its copy in. */
enum class InsightLanguage {
    EN,
    DE,
    ;

    companion object {
        /** The process-wide language. The host app sets it; any thread may read it. Default: English. */
        @JvmStatic
        @Volatile
        var appDefault: InsightLanguage = EN

        /** The thread-scoped language of [withLanguage]. Unset means "use the app default". */
        private val scoped = ThreadLocal<InsightLanguage?>()

        /** The language copy is written in right now, on the calling thread. */
        @JvmStatic
        val current: InsightLanguage
            get() = scoped.get() ?: appDefault

        /**
         * Runs [block] with [language] as the current language on the calling thread and puts the
         * previous scope back afterwards, also when [block] throws. Calls nest. The scope does not
         * follow work handed to another thread; it is meant for tests and previews.
         */
        @JvmStatic
        fun <T> withLanguage(language: InsightLanguage, block: () -> T): T {
            val previous = scoped.get()
            scoped.set(language)
            try {
                return block()
            } finally {
                if (previous == null) scoped.remove() else scoped.set(previous)
            }
        }
    }
}

/** Pick the English or the German wording for the current language. */
internal fun loc(en: String, de: String): String =
    if (InsightLanguage.current == InsightLanguage.DE) de else en

/**
 * A number with one decimal: "5.3" in English, "5,3" in German. Written the way the Swift engine writes
 * it (`String(format: "%.1f")`): the EXACT binary value, rounded half-to-even. `String.format` on the JVM
 * rounds half-up, so a mean of exactly 5.25 would read "5.3" here and "5.2" on iOS (issue #54).
 */
internal fun locDecimal(value: Double): String {
    if (!value.isFinite()) return value.toString()
    val text = java.math.BigDecimal(value).setScale(1, java.math.RoundingMode.HALF_EVEN).toPlainString()
    return if (InsightLanguage.current == InsightLanguage.DE) text.replace(".", ",") else text
}

/** „label“ — German sentences name a logged factor as a quoted entry name, so the label stays in its
 *  base form whatever case the sentence would otherwise need. */
internal fun quoted(label: String): String = "\u201E$label\u201C"
