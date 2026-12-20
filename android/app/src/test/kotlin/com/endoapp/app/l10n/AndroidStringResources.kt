// Test-side reader for the app's string resources (issue #52): `res/values/strings.xml` (English) and
// `res/values-de/strings.xml` (German). The audits read the FILES, not the compiled resources, so every
// entry is scanned whether or not a copy object lists it.
package com.endoapp.app.l10n

import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/** One `<string>` entry: the text a person reads (Android escapes undone) and its `translatable` flag. */
data class AndroidString(val name: String, val value: String, val translatable: Boolean)

object AndroidStringResources {

    const val ENGLISH_PATH = "android/app/src/main/res/values/strings.xml"
    const val GERMAN_PATH = "android/app/src/main/res/values-de/strings.xml"

    /** Keys with this prefix are legal or disclaimer texts: they have to name what the app does NOT do
     *  ("does not diagnose"), so they are exempt from the claims scans. `StringResourcesTest` pins the list. */
    const val LEGAL_PREFIX = "legal_"

    private val FORMAT_SPECIFIER = Regex("""%(\d+\$)?(\.\d+)?[ds]""")

    /** Every `<string>` of [file], in file order. Any other resource element (plurals, string-array) is an
     *  error: this reader would not see its text, so it could ship unscanned. */
    fun read(file: File): List<AndroidString> {
        if (!file.isFile) throw AssertionError("${file.path} is missing (fail, never skip).")
        val root = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(file).documentElement
        val out = ArrayList<AndroidString>()
        val children = root.childNodes
        for (i in 0 until children.length) {
            val node = children.item(i) as? Element ?: continue
            if (node.tagName != "string") {
                throw AssertionError("${file.name}: <${node.tagName}> is not read by the audit; teach AndroidStringResources first")
            }
            out += AndroidString(
                name = node.getAttribute("name"),
                value = unescape(node.textContent),
                translatable = node.getAttribute("translatable") != "false",
            )
        }
        return out
    }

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
