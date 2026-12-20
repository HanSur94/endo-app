package com.endoapp.app.designsystem

import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.junit4.createComposeRule
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * Proves the Bloom theme wires the brand tokens into BOTH the derived M3 `ColorScheme` and the
 * `LocalBloomColors` composition local — so stock M3 components render on-brand and screens can
 * read the full palette, in light and in dark. Runs on the JVM Robolectric+Compose lane (BloomHarnessSmokeTest).
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class BloomThemeTest {

    @get:Rule
    val composeRule = createComposeRule()

    @Test
    fun themeExposesPlumPrimaryAndBloomTokens() {
        var schemePrimary: Color? = null
        var bloomPlum: Color? = null
        var bloomCanvas: Color? = null

        composeRule.setContent {
            BloomTheme {
                schemePrimary = MaterialTheme.colorScheme.primary
                bloomPlum = LocalBloomColors.current.plum
                bloomCanvas = LocalBloomColors.current.canvas
            }
        }

        composeRule.runOnIdle {
            // The derived M3 scheme's primary is Bloom plum — stock Buttons etc. render on-brand.
            assertEquals(Color(0xFF6E2153), schemePrimary)
            // The full Bloom palette flows through LocalBloomColors.
            assertEquals(Color(0xFF6E2153), bloomPlum)
            assertEquals(Color(0xFFE9E0E6), bloomCanvas)
        }
    }

    @Test
    fun allSeventeenTokensCarryTheUiSpecHexValues() {
        val c = bloomLightColors
        assertEquals(Color(0xFFE9E0E6), c.canvas)
        assertEquals(Color(0xFFFBF8FA), c.surface)
        assertEquals(Color(0xFFF3ECF0), c.surfaceSunken)
        assertEquals(Color(0xFFFFFFFF), c.card)
        assertEquals(Color(0xFF2A1020), c.ink)
        assertEquals(Color(0xFF7A5E70), c.inkSecondary)
        assertEquals(Color(0xFFA997A4), c.inkMuted)
        assertEquals(Color(0xFFEF6E8E), c.rose)
        assertEquals(Color(0xFFDC4F73), c.roseDeep)
        assertEquals(Color(0xFF6E2153), c.plum)
        assertEquals(Color(0xFF4A1338), c.plumDeep)
        assertEquals(Color(0xFFF7B544), c.gold)
        assertEquals(Color(0xFFF7E3EA), c.petal)
        assertEquals(Color(0xFFEDD9E4), c.petalLine)
        assertEquals(Color(0xFFE8DCE5), c.strokeSubtle)
        assertEquals(Color(0xFF3DA5A0), c.teal)
        assertEquals(Color(0xFF5B6CB0), c.indigo)
        // The four tokens the adaptive palette added. In light mode they equal existing tokens, so the
        // light theme looks exactly as before.
        assertEquals(c.plum, c.plumFill)
        assertEquals(Color(0xFFFFFFFF), c.onFill)
        assertEquals(c.rose, c.heroStart)
        assertEquals(c.plum, c.heroEnd)
    }

    @Test
    fun darkPaletteCarriesTheIosDarkValues() {
        // The dark column of the iOS adaptive palette (Sources/EndoApp/DesignSystem/BloomColors.swift).
        val c = bloomDarkColors
        assertEquals(Color(0xFF140E12), c.canvas)
        assertEquals(Color(0xFF2A2027), c.surface)
        assertEquals(Color(0xFF1E161B), c.surfaceSunken)
        assertEquals(Color(0xFF241B21), c.card)
        assertEquals(Color(0xFFF6ECF2), c.ink)
        assertEquals(Color(0xFFC9B4C1), c.inkSecondary)
        assertEquals(Color(0xFF9D8996), c.inkMuted)
        assertEquals(Color(0xFFF2809D), c.rose)
        assertEquals(Color(0xFFE8698A), c.roseDeep)
        assertEquals(Color(0xFFE08BC0), c.plum)
        assertEquals(Color(0xFF9A3A78), c.plumFill)
        assertEquals(Color(0xFFFFFFFF), c.onFill)
        assertEquals(Color(0xFF4A1338), c.plumDeep)
        assertEquals(Color(0xFFF7B544), c.gold)
        assertEquals(Color(0xFF3C2233), c.petal)
        assertEquals(Color(0xFF523046), c.petalLine)
        assertEquals(Color(0xFF3C2E37), c.strokeSubtle)
        assertEquals(Color(0xFF54BEB8), c.teal)
        assertEquals(Color(0xFF8292D6), c.indigo)
        assertEquals(Color(0xFFB04066), c.heroStart)
        assertEquals(Color(0xFF541840), c.heroEnd)
    }

    @Test
    fun darkPaletteMatchesTheSwiftSource() {
        // Read the dark triples out of the Swift file, so a change on iOS that is not mirrored here fails.
        val root = System.getProperty("endo.repoRoot") ?: error("endo.repoRoot is not set")
        val swift = java.io.File(root, "Sources/EndoApp/DesignSystem/BloomColors.swift").readText()
        val row = Regex("""static let bloom(\w+)\s*=\s*bloom\(light: \((\d+), (\d+), (\d+)\),\s*dark: \((\d+), (\d+), (\d+)\)\)""")
        val rows = row.findAll(swift).associate { m ->
            val v = m.groupValues
            v[1].replaceFirstChar { it.lowercase() } to (
                Color(v[2].toInt(), v[3].toInt(), v[4].toInt()) to Color(v[5].toInt(), v[6].toInt(), v[7].toInt())
            )
        }
        val light = bloomLightColors
        val dark = bloomDarkColors
        val mine: Map<String, Pair<Color, Color>> = mapOf(
            "canvas" to (light.canvas to dark.canvas), "surface" to (light.surface to dark.surface),
            "surfaceSunken" to (light.surfaceSunken to dark.surfaceSunken), "card" to (light.card to dark.card),
            "ink" to (light.ink to dark.ink), "inkSecondary" to (light.inkSecondary to dark.inkSecondary),
            "inkMuted" to (light.inkMuted to dark.inkMuted), "rose" to (light.rose to dark.rose),
            "roseDeep" to (light.roseDeep to dark.roseDeep), "plum" to (light.plum to dark.plum),
            "plumFill" to (light.plumFill to dark.plumFill), "plumDeep" to (light.plumDeep to dark.plumDeep),
            "gold" to (light.gold to dark.gold), "petal" to (light.petal to dark.petal),
            "petalLine" to (light.petalLine to dark.petalLine), "strokeSubtle" to (light.strokeSubtle to dark.strokeSubtle),
            "teal" to (light.teal to dark.teal), "indigo" to (light.indigo to dark.indigo),
            "heroStart" to (light.heroStart to dark.heroStart), "heroEnd" to (light.heroEnd to dark.heroEnd),
        )
        assertEquals("every Swift token is mirrored (and nothing else)", rows.keys.sorted(), mine.keys.sorted())
        for ((name, pair) in mine) assertEquals("token $name (light, dark)", rows.getValue(name), pair)
    }

    @Test
    fun themeFollowsTheDarkFlag() {
        var canvas: Color? = null
        var background: Color? = null
        var primary: Color? = null
        composeRule.setContent {
            BloomTheme(darkTheme = true) {
                canvas = LocalBloomColors.current.canvas
                background = MaterialTheme.colorScheme.background
                primary = MaterialTheme.colorScheme.primary
            }
        }
        composeRule.runOnIdle {
            assertEquals(Color(0xFF140E12), canvas)
            assertEquals("the M3 scheme follows the Bloom palette", Color(0xFF140E12), background)
            assertEquals("stock M3 text in primary is the orchid text plum", Color(0xFFE08BC0), primary)
        }
    }

    // --- Contrast (WCAG 2.x relative luminance), both palettes ---

    private fun channel(c: Float): Double {
        val v = c.toDouble()
        return if (v <= 0.03928) v / 12.92 else Math.pow((v + 0.055) / 1.055, 2.4)
    }
    private fun luminance(c: Color): Double = 0.2126 * channel(c.red) + 0.7152 * channel(c.green) + 0.0722 * channel(c.blue)
    private fun contrast(a: Color, b: Color): Double {
        val hi = maxOf(luminance(a), luminance(b))
        val lo = minOf(luminance(a), luminance(b))
        return (hi + 0.05) / (lo + 0.05)
    }

    @Test
    fun textStaysReadableInBothPalettes() {
        for ((name, c) in listOf("light" to bloomLightColors, "dark" to bloomDarkColors)) {
            for ((bgName, bg) in listOf("canvas" to c.canvas, "card" to c.card, "surface" to c.surface, "petal" to c.petal)) {
                assertTrue("$name: ink on $bgName", contrast(c.ink, bg) >= 7.0)
                assertTrue("$name: plum (text) on $bgName", contrast(c.plum, bg) >= 4.5)
            }
            assertTrue("$name: inkSecondary on card", contrast(c.inkSecondary, c.card) >= 4.5)
            assertTrue("$name: white on plumFill (buttons, selected chips, switches)", contrast(c.onFill, c.plumFill) >= 4.5)
            assertTrue("$name: white on the cycle card's gradient end", contrast(c.onFill, c.heroEnd) >= 4.5)
        }
        // The reason the dark palette has its own tokens: the light values would fail on dark surfaces.
        val dark = bloomDarkColors
        assertTrue("dark plum as a fill would not carry white text", contrast(dark.onFill, dark.plum) < 4.5)
        assertTrue("the light plum would be unreadable as text on the dark card", contrast(bloomLightColors.plum, dark.card) < 3.0)
        assertTrue("dark: white on the cycle card's gradient start", contrast(dark.onFill, dark.heroStart) >= 4.5)
        assertTrue("dark: inkSecondary on canvas", contrast(dark.inkSecondary, dark.canvas) >= 4.5)
        assertTrue("dark: inkMuted on card", contrast(dark.inkMuted, dark.card) >= 4.5)
    }

    @Test
    fun noFillBehindWhiteTextUsesTheTextPlum() {
        // In dark mode `plum` is a light orchid. A background or a switch track painted with it would put
        // white text on a light fill. Fills use plumFill; this scan keeps it that way.
        val root = System.getProperty("endo.repoRoot") ?: error("endo.repoRoot is not set")
        val sources = java.io.File(root, "android/app/src/main/kotlin/com/endoapp/app").walkTopDown()
            .filter { it.isFile && it.extension == "kt" }.toList()
        assertTrue(sources.size > 50)
        val fillWithTextPlum = Regex("""(background\([^)\n]*colors\.plum\b|containerColor = colors\.plum\b|checkedTrackColor = colors\.plum\b)""")
        val offenders = sources.flatMap { f ->
            f.readLines().mapIndexedNotNull { i, line -> if (fillWithTextPlum.containsMatchIn(line)) "${f.name}:${i + 1}" else null }
        }
        assertEquals(emptyList<String>(), offenders)
        // And no screen hard-codes white: text on a fill is the onFill token.
        val white = sources.filter { it.readText().contains("Color.White") }.map { it.name }
        assertEquals(emptyList<String>(), white)
    }

    @Test
    fun launchWindowHasADarkCanvas() {
        val root = System.getProperty("endo.repoRoot") ?: error("endo.repoRoot is not set")
        val res = java.io.File(root, "android/app/src/main/res")
        assertTrue(java.io.File(res, "values/colors.xml").readText().contains("#FFE9E0E6"))
        assertTrue(java.io.File(res, "values-night/colors.xml").readText().contains("#FF140E12"))
        assertTrue(java.io.File(res, "values-night/themes.xml").readText().contains("Theme.Material.NoActionBar"))
    }
}
