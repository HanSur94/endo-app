// Test-side reader for the app's string resources (issue #52): `res/values/strings.xml` (English) and
// `res/values-de/strings.xml` (German). The audits read the FILES, not the compiled resources, so every
// entry is scanned whether or not a copy object lists it.
package com.endoapp.app.l10n

import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * One text a person reads (Android escapes undone) and its `translatable` flag: a `<string>`, or one
 * `<item>` of a `<plurals>`. A plural item is named `<plurals name>#<quantity>`, so every quantity is an
 * entry of its own and goes through every audit.
 */
data class AndroidString(val name: String, val value: String, val translatable: Boolean) {
    /** The resource this text belongs to, as Kotlin code names it. */
    val codeReference: String
        get() = if ('#' in name) "R.plurals.${name.substringBefore('#')}" else "R.string.$name"
}

object AndroidStringResources {

    const val ENGLISH_PATH = "android/app/src/main/res/values/strings.xml"
    const val GERMAN_PATH = "android/app/src/main/res/values-de/strings.xml"

    /** Keys with this prefix are legal or disclaimer texts: they have to name what the app does NOT do
     *  ("does not diagnose"), so they are exempt from the claims scans. `StringResourcesTest` pins the list. */
    const val LEGAL_PREFIX = "legal_"

    private val FORMAT_SPECIFIER = Regex("""%(\d+\$)?(\.\d+)?[ds]""")

    /** Every `<string>` and every `<plurals>` item of [file], in file order. Any other resource element
     *  (string-array) is an error: this reader would not see its text, so it could ship unscanned. */
    fun read(file: File): List<AndroidString> {
        if (!file.isFile) throw AssertionError("${file.path} is missing (fail, never skip).")
        val root = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(file).documentElement
        return elements(root).flatMap { node ->
            val name = node.getAttribute("name")
            val translatable = node.getAttribute("translatable") != "false"
            when (node.tagName) {
                "string" -> listOf(AndroidString(name, unescape(node.textContent), translatable))
                "plurals" -> elements(node).map { item ->
                    val quantity = item.getAttribute("quantity")
                    if (item.tagName != "item" || quantity.isEmpty()) unreadable(file, "$name/${item.tagName}")
                    AndroidString("$name#$quantity", unescape(item.textContent), translatable)
                }.ifEmpty { unreadable(file, "$name (no items)") }
                else -> unreadable(file, node.tagName)
            }
        }
    }

    private fun elements(parent: Element): List<Element> =
        (0 until parent.childNodes.length).mapNotNull { parent.childNodes.item(it) as? Element }

    private fun unreadable(file: File, what: String): Nothing =
        throw AssertionError("${file.name}: <$what> is not read by the audit; teach AndroidStringResources first")

    fun english(repoRoot: File): List<AndroidString> = read(File(repoRoot, ENGLISH_PATH))

    fun german(repoRoot: File): List<AndroidString> = read(File(repoRoot, GERMAN_PATH))

    /** The format specifiers of [text], sorted: "%1$d", "%2$s". Both languages must carry the same ones. */
    fun specifiers(text: String): List<String> = FORMAT_SPECIFIER.findAll(text).map { it.value }.sorted().toList()

    /** `%1$d` and `%2$s` become "0", so a specifier is not read as a percent claim. */
    fun withoutFormatSpecifiers(text: String): String = FORMAT_SPECIFIER.replace(text, "0")

    /** Undo the Android resource escapes: `\'`, `\"`, `\n`, `\\`, a leading `\@` or `\?`. */
    internal fun unescape(raw: String): String {
        val out = StringBuilder()
        var i = 0
        while (i < raw.length) {
            val c = raw[i]
            if (c == '\\' && i + 1 < raw.length) {
                out.append(if (raw[i + 1] == 'n') '\n' else raw[i + 1])
                i += 2
            } else {
                out.append(c)
                i += 1
            }
        }
        return out.toString()
    }
}
