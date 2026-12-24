// The words for bleeding the person can choose from, and the Settings labels around that choice. The
// Kotlin side of the iOS `Terminology` (wording: iOS, with this app's own name in the section title).
package com.endoapp.app.content

import com.endoapp.app.R
import com.endoapp.app.terminology.BleedingTerm
import java.util.Locale

object TerminologyCopy : AuditableCopy {
    val SECTION: String get() = str(R.string.terminology_section)
    val PRONOUNS: String get() = str(R.string.terminology_pronouns)
    val DISPLAY_NAME: String get() = str(R.string.terminology_display_name)

    /** The word on its own, as a heading or a choice: "Period" / "Periode". */
    fun title(term: BleedingTerm): String = when (term) {
        BleedingTerm.BLEEDING -> str(R.string.terminology_bleeding)
        BleedingTerm.PERIOD -> str(R.string.terminology_period)
        BleedingTerm.MENSTRUATION -> str(R.string.terminology_menstruation)
    }

    /** The word inside a sentence: "period" / "Periode". */
    fun noun(term: BleedingTerm): String = midSentence(title(term))

    /** A label moved into a sentence. English lowercases it; German nouns keep their capital. */
    fun midSentence(label: String): String =
        if (AppStrings.languageTag == "de") label else label.lowercase(Locale.ENGLISH)

    override val auditableStrings: List<String>
        get() = listOf(SECTION, PRONOUNS, DISPLAY_NAME) + BleedingTerm.entries.flatMap { listOf(title(it), noun(it)) }
}
