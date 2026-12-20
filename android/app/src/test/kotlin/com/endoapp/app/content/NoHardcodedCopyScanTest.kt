package com.endoapp.app.content

import com.endoapp.app.l10n.L10nSourceRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * User-facing text lives in the string resources, not in Kotlin (issue #52). A literal typed into a
 * composable would be English in every language and would escape both claims audits.
 *
 * The scan looks at the places text reaches the screen or a screen reader: `Text("…")`,
 * `text = "…"`, `contentDescription = "…"`, `stateDescription = "…"`, `title = "…"`, `label = "…"`.
 * A literal there may hold symbols, digits and templates, but no word of three letters or more.
 *
 * Out of scope on purpose: the files that ARE the English source of a text kept in Kotlin
 * (`Disclaimer`, `PrivacyPolicyText`, `StoreListingCopy`, the claims-policy lists).
 */
class NoHardcodedCopyScanTest {

    private val sinks = Regex(
        """(?:\bText\(\s*|\btext\s*=\s*|contentDescription\s*=\s*|stateDescription\s*=\s*|\btitle\s*=\s*|\blabel\s*=\s*)"((?:[^"\\]|\\.)*)"""",
    )
    private val template = Regex("""\$\{[^}]*\}|\$\w+(\.\w+)*""")
    private val word = Regex("""\p{L}{3,}""")

    private fun findings(source: String): List<String> =
        sinks.findAll(source).map { it.groupValues[1] }
            .filter { literal -> word.containsMatchIn(template.replace(literal, "")) }
            .toList()

    @Test
    fun noComposableCarriesALiteralSentence() {
        val main = File(L10nSourceRegistry.repoRoot(), "android/app/src/main/kotlin")
        val files = main.walkTopDown().filter { it.extension == "kt" }.toList()
        assertTrue("the scan must see the app's sources (saw ${files.size})", files.size > 100)
        val hits = files.flatMap { file -> findings(file.readText()).map { "${file.relativeTo(main)}: \"$it\"" } }
        assertEquals("Move these to res/values/strings.xml (and values-de):", emptyList<String>(), hits)
    }

    @Test
    fun scanCatchesALiteral_andLetsTemplatesThrough() {
        assertEquals(listOf("Loading"), findings("""Modifier.semantics { contentDescription = "Loading" }"""))
        assertEquals(listOf("Insights"), findings("""Text(text = "Insights", style = bloomTitle)"""))
        assertEquals(listOf("Cancel"), findings("""Text("Cancel", color = c)"""))
        assertEquals(emptyList<String>(), findings("""Text(text = "${'$'}severity", style = s)"""))
        assertEquals(emptyList<String>(), findings("""contentDescription = "${'$'}label, ${'$'}{TrackingCopy.NOT_LOGGED}""""))
        assertEquals(emptyList<String>(), findings("""Text(text = "—")"""))
    }
}
