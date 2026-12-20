package com.endoapp.app.designsystem

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Color

/**
 * The Material 3 `ColorScheme` DERIVED from the Bloom tokens per `19-UI-SPEC.md`
 * §Material 3 `ColorScheme` mapping — so stock M3 components (`Button`, `NavigationBar`, `Text`,
 * `Surface`, sheets) inherit Bloom without per-call overrides. This is the Compose analog of iOS's
 * `BloomTabBarAppearance`.
 *
 * `surfaceTint = Color.Transparent` DISABLES M3 tonal-elevation tinting — Bloom owns its shadows
 * and fills, so raised surfaces (card, surface) stay flat and on-brand instead of being recolored
 * by an elevation overlay. This is NOT Material You: no wallpaper color is ever sampled.
 */
private val bloomLightColorScheme: ColorScheme = lightColorScheme(
    primary = Color(0xFF6E2153),              // plum
    onPrimary = Color(0xFFFFFFFF),            // card
    primaryContainer = Color(0xFFF7E3EA),     // petal
    onPrimaryContainer = Color(0xFF6E2153),   // plum
    secondary = Color(0xFFEF6E8E),            // rose
    onSecondary = Color(0xFFFFFFFF),          // card
    secondaryContainer = Color(0xFFF7E3EA),   // petal
    onSecondaryContainer = Color(0xFF4A1338), // plumDeep
    tertiary = Color(0xFFF7B544),             // gold
    onTertiary = Color(0xFF2A1020),           // ink
    background = Color(0xFFE9E0E6),           // canvas
    onBackground = Color(0xFF2A1020),         // ink
    surface = Color(0xFFFBF8FA),             // surface
    onSurface = Color(0xFF2A1020),           // ink
    surfaceVariant = Color(0xFFF3ECF0),       // surfaceSunken
    onSurfaceVariant = Color(0xFF7A5E70),     // inkSecondary
    surfaceContainerLowest = Color(0xFFFFFFFF), // card
    surfaceContainer = Color(0xFFFBF8FA),     // surface
    outline = Color(0xFFE8DCE5),             // strokeSubtle
    outlineVariant = Color(0xFFEDD9E4),       // petalLine
    error = Color(0xFFDC4F73),               // roseDeep
    onError = Color(0xFFFFFFFF),             // card
    errorContainer = Color(0xFFF7E3EA),       // petal
    onErrorContainer = Color(0xFF4A1338),     // plumDeep
    scrim = Color(0xFF4A1338),               // plumDeep
    surfaceTint = Color.Transparent,          // disable tonal-elevation tinting (flat Bloom surfaces)
)

/**
 * The dark Material 3 scheme, derived from [bloomDarkColors]. `primary` is the orchid text plum with a
 * deep-plum `onPrimary`, the usual dark-scheme shape, so a stock component that draws `primary` as text
 * on a dark surface stays legible. Bloom's own filled controls use `plumFill` + `onFill` directly.
 */
private val bloomDarkColorScheme: ColorScheme = darkColorScheme(
    primary = Color(0xFFE08BC0),              // plum (orchid)
    onPrimary = Color(0xFF4A1338),            // plumDeep
    primaryContainer = Color(0xFF3C2233),     // petal
    onPrimaryContainer = Color(0xFFE08BC0),   // plum
    secondary = Color(0xFFF2809D),            // rose
    onSecondary = Color(0xFF140E12),          // canvas
    secondaryContainer = Color(0xFF3C2233),   // petal
    onSecondaryContainer = Color(0xFFF6ECF2), // ink
    tertiary = Color(0xFFF7B544),             // gold
    onTertiary = Color(0xFF140E12),           // canvas
    background = Color(0xFF140E12),           // canvas
    onBackground = Color(0xFFF6ECF2),         // ink
    surface = Color(0xFF2A2027),              // surface
    onSurface = Color(0xFFF6ECF2),            // ink
    surfaceVariant = Color(0xFF1E161B),       // surfaceSunken
    onSurfaceVariant = Color(0xFFC9B4C1),     // inkSecondary
    surfaceContainerLowest = Color(0xFF241B21), // card
    surfaceContainer = Color(0xFF2A2027),     // surface
    outline = Color(0xFF3C2E37),              // strokeSubtle
    outlineVariant = Color(0xFF523046),       // petalLine
    error = Color(0xFFE8698A),                // roseDeep
    onError = Color(0xFF140E12),              // canvas
    errorContainer = Color(0xFF3C2233),       // petal
    onErrorContainer = Color(0xFFF6ECF2),     // ink
    scrim = Color(0xFF000000),
    surfaceTint = Color.Transparent,          // disable tonal-elevation tinting (flat Bloom surfaces)
)

/**
 * The Bloom theme wrapper. Every screen composes inside `BloomTheme { … }`:
 * - provides [LocalBloomColors] (the brand tokens) down the composition, and
 * - wraps content in a `MaterialTheme` carrying the derived light or dark scheme,
 *   [BloomTypography], and [BloomShapes].
 *
 * Follows the system light / dark setting (there is no in-app switch, as on iOS). NEVER call
 * `dynamicLightColorScheme()`/`dynamicDarkColorScheme()` — Bloom tokens are brand- and chart-semantic;
 * wallpaper recoloring is a locked anti-feature (guarded by `NoDynamicColorScanTest`).
 *
 * @param darkTheme defaults to the system setting; tests and previews pass it explicitly.
 */
@Composable
fun BloomTheme(darkTheme: Boolean = isSystemInDarkTheme(), content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalBloomColors provides if (darkTheme) bloomDarkColors else bloomLightColors) {
        MaterialTheme(
            colorScheme = if (darkTheme) bloomDarkColorScheme else bloomLightColorScheme,
            typography = BloomTypography,
            shapes = BloomShapes,
            content = content,
        )
    }
}
