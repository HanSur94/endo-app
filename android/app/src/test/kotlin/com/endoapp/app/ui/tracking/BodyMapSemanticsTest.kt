package com.endoapp.app.ui.tracking

import androidx.activity.ComponentActivity
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.unit.dp
import com.endoapp.app.content.TrackingCopy
import com.endoapp.app.designsystem.BloomTheme
import com.endoapp.app.domain.isSuperseded
import com.endoapp.app.domain.selectable
import com.endoapp.insights.BodyRegion
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * The accessible-BodyMap contract (SYMP-02, threat T-20-03) proven on the semantics tree (JVM
 * Robolectric+Compose lane):
 *
 * 1. Every area offered for a new mark (19 front + 14 back = the 33 [BodyRegion.selectable]) exposes a
 *    focusable ≥48dp `Role.Button` hotspot with a non-empty (neutral, non-gendered) contentDescription
 *    + a "severity N of 10"/"not marked" stateDescription + a `bodymap.region.<raw>` testTag.
 * 2. The non-visual "All areas (list)" fallback lists those same 33 (`bodymap.list.<raw>`), each a
 *    Role.Button carrying the same semantics.
 * 3. Completing the map THROUGH the list fallback sets the SAME `DayDraft.pain` point as a hotspot
 *    would — the visual and non-visual paths are one.
 * 4. The three superseded 1.0 areas (shoulder / hips / upper thighs) are NOT offered for a new mark (no
 *    hotspot, no list row), but a day that already carries one keeps it visible and editable.
 *
 * The screen is taller than the Robolectric default so the full-width silhouette's hotspots are all
 * inside the window for the real-touch assertions.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "w360dp-h1200dp")
class BodyMapSemanticsTest {

    @get:Rule
    val composeRule = createAndroidComposeRule<ComponentActivity>()

    // Pinned independently of BodySilhouette's own lists (iOS `frontRegions` / `backRegions`).
    private val frontRegions = listOf(
        BodyRegion.HEAD, BodyRegion.SHOULDER_LEFT, BodyRegion.SHOULDER_RIGHT, BodyRegion.CHEST_DIAPHRAGM,
        BodyRegion.RIBS_LEFT, BodyRegion.RIBS_RIGHT, BodyRegion.UPPER_ABDOMEN, BodyRegion.MID_ABDOMEN,
        BodyRegion.LOWER_QUADRANT_LEFT, BodyRegion.LOWER_QUADRANT_RIGHT, BodyRegion.LOWER_ABDOMEN_PELVIS,
        BodyRegion.BLADDER, BodyRegion.GROIN_LEFT, BodyRegion.GROIN_RIGHT, BodyRegion.PELVIC_FLOOR,
        BodyRegion.THIGH_LEFT, BodyRegion.THIGH_RIGHT, BodyRegion.LOWER_LEG_LEFT, BodyRegion.LOWER_LEG_RIGHT,
    )
    private val backRegions = listOf(
        BodyRegion.NECK, BodyRegion.UPPER_BACK, BodyRegion.MID_BACK, BodyRegion.FLANK_LEFT,
        BodyRegion.FLANK_RIGHT, BodyRegion.LOWER_BACK, BodyRegion.SACRUM_TAILBONE, BodyRegion.HIP_LEFT,
        BodyRegion.HIP_RIGHT, BodyRegion.BUTTOCK_LEFT, BodyRegion.BUTTOCK_RIGHT, BodyRegion.RECTAL_BOWEL,
        BodyRegion.BACK_THIGH_LEFT, BodyRegion.BACK_THIGH_RIGHT,
    )
    private val superseded = listOf(BodyRegion.SHOULDER, BodyRegion.HIPS, BodyRegion.UPPER_THIGHS)

    private fun hasRole(role: Role) = SemanticsMatcher.expectValue(SemanticsProperties.Role, role)
    private fun hasState(text: String) =
        SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, text)

    /** Drive a node's click via its semantics OnClick action (works regardless of on-screen position). */
    private fun clickAction(tag: String) =
        composeRule.onNodeWithTag(tag).performSemanticsAction(SemanticsActions.OnClick)

    private fun setBodyMap(initial: DayDraft = DayDraft()): () -> DayDraft {
        val draftState = mutableStateOf(initial)
        composeRule.setContent {
            BloomTheme {
                BodyMapView(
                    draft = draftState.value,
                    onSetRegion = { region, sev ->
                        draftState.value = draftState.value.copy(
                            pain = draftState.value.pain.toMutableMap().apply { put(region, sev) },
                        )
                    },
                    onClearRegion = { region ->
                        draftState.value = draftState.value.copy(
                            pain = draftState.value.pain.toMutableMap().apply { remove(region) },
                        )
                    },
                )
            }
        }
        return { draftState.value }
    }

    private fun assertHotspot(region: BodyRegion, expectedState: String) {
        val label = TrackingCopy.bodyRegionLabels.getValue(region)
        composeRule.onNodeWithTag("bodymap.region.${region.raw}")
            .assertExists()
            .assert(hasRole(Role.Button))
            .assert(hasContentDescription(label))
            .assert(hasState(expectedState))
            .assertWidthIsAtLeast(48.dp)
            .assertHeightIsAtLeast(48.dp)
    }

    @Test
    fun everySelectableRegion_exposesAFocusableHotspot_withRequiredSemantics() {
        assertEquals(19, frontRegions.size)
        assertEquals(14, backRegions.size)
        assertEquals(BodyRegion.selectable.toSet(), (frontRegions + backRegions).toSet())
        setBodyMap()

        // Front side: its 19 hotspots are present with the required a11y contract.
        frontRegions.forEach { assertHotspot(it, TrackingCopy.NOT_MARKED) }
        backRegions.forEach { composeRule.onNodeWithTag("bodymap.region.${it.raw}").assertDoesNotExist() }

        // Toggle to the back side and assert its 14 hotspots — front + back = all 33 selectable areas.
        composeRule.onNodeWithTag("bodymap.side.back").performClick()
        composeRule.waitForIdle()
        backRegions.forEach { assertHotspot(it, TrackingCopy.NOT_MARKED) }
        frontRegions.forEach { composeRule.onNodeWithTag("bodymap.region.${it.raw}").assertDoesNotExist() }
    }

    @Test
    fun supersededRegions_areNotOfferedForANewMark() {
        setBodyMap()

        // No hotspot on either side...
        superseded.forEach { composeRule.onNodeWithTag("bodymap.region.${it.raw}").assertDoesNotExist() }
        composeRule.onNodeWithTag("bodymap.side.back").performClick()
        composeRule.waitForIdle()
        superseded.forEach { composeRule.onNodeWithTag("bodymap.region.${it.raw}").assertDoesNotExist() }

        // ...and no list row while unmarked.
        clickAction("bodymap.listFallback")
        composeRule.waitForIdle()
        superseded.forEach { composeRule.onNodeWithTag("bodymap.list.${it.raw}").assertDoesNotExist() }
    }

    @Test
    fun aDayThatAlreadyCarriesASupersededRegion_keepsItVisible_editable_andClearable() {
        // An earlier log: "Hips" marked at 4 before the left/right pair existed.
        val readDraft = setBodyMap(DayDraft(pain = mapOf(BodyRegion.HIPS to 4)))
        val hips = BodyRegion.HIPS.raw
        val hipsLabel = TrackingCopy.bodyRegionLabels.getValue(BodyRegion.HIPS)

        // Still no hotspot (it is not offered), but the mark is in the summary and in the list.
        composeRule.onNodeWithTag("bodymap.region.$hips").assertDoesNotExist()
        composeRule.onNodeWithTag("bodymap.marked.$hips")
            .assertExists()
            .assert(hasRole(Role.Button))
            .assert(hasContentDescription(hipsLabel))
            .assert(hasState(TrackingCopy.severityStateDescription(4)))
        clickAction("bodymap.listFallback")
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("bodymap.list.$hips")
            .assertExists()
            .assert(hasState(TrackingCopy.severityStateDescription(4)))
        // The other superseded areas are not marked, so they are still not listed.
        composeRule.onNodeWithTag("bodymap.list.${BodyRegion.SHOULDER.raw}").assertDoesNotExist()
        composeRule.onNodeWithTag("bodymap.list.${BodyRegion.UPPER_THIGHS.raw}").assertDoesNotExist()

        // The summary row opens the SAME severity sheet: change it to Severe (9)...
        clickAction("bodymap.marked.$hips")
        composeRule.waitForIdle()
        clickAction("daylog.severityPreset.severe")
        composeRule.waitForIdle()
        assertEquals(9, readDraft().pain[BodyRegion.HIPS])

        // ...and clear it. Once cleared it is no longer offered anywhere.
        clickAction("bodymap.region.$hips.clear")
        composeRule.waitForIdle()
        assertFalse(readDraft().pain.containsKey(BodyRegion.HIPS))
        composeRule.onNodeWithTag("bodymap.marked.$hips").assertDoesNotExist()
        composeRule.onNodeWithTag("bodymap.list.$hips").assertDoesNotExist()
    }

    @Test
    fun aSupersededMarkWithNoSeverity_isStillVisible() {
        // An earlier log can carry a mark whose severity was never specified — with no hotspot for a
        // superseded area, the summary and the list are the only places it can show.
        setBodyMap(DayDraft(pain = mapOf(BodyRegion.UPPER_THIGHS to null)))
        val raw = BodyRegion.UPPER_THIGHS.raw

        composeRule.onNodeWithTag("bodymap.marked.$raw").assertExists().assert(hasRole(Role.Button))
        clickAction("bodymap.listFallback")
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("bodymap.list.$raw").assertExists()
    }

    @Test
    fun listFallback_listsEverySelectableRegion_asButtons_withSemantics() {
        setBodyMap()

        clickAction("bodymap.listFallback")
        composeRule.waitForIdle()

        (frontRegions + backRegions).forEach { region ->
            assertFalse(region.isSuperseded)
            val label = TrackingCopy.bodyRegionLabels.getValue(region)
            composeRule.onNodeWithTag("bodymap.list.${region.raw}")
                .assertExists()
                .assert(hasRole(Role.Button))
                .assert(hasContentDescription(label))
                .assert(hasState(TrackingCopy.NOT_MARKED))
        }
    }

    @Test
    fun touchingAClusteredHotspotCentre_marksThatRegion_notAnOverlappingNeighbour() {
        // The abdomen/pelvis cluster's ≥48dp boxes overlap; a real touch at each centre must reach its
        // own region — the 1.0 areas and the finer ones packed around them alike.
        val clustered = listOf(
            BodyRegion.MID_ABDOMEN, BodyRegion.LOWER_ABDOMEN_PELVIS, BodyRegion.LOWER_QUADRANT_LEFT,
            BodyRegion.LOWER_QUADRANT_RIGHT, BodyRegion.BLADDER, BodyRegion.GROIN_LEFT,
            BodyRegion.GROIN_RIGHT, BodyRegion.PELVIC_FLOOR,
        )
        val readDraft = setBodyMap()

        clustered.forEach { region ->
            composeRule.onNodeWithTag("bodymap.region.${region.raw}").performClick()
            composeRule.waitForIdle()
            clickAction("daylog.severityPreset.moderate")
            composeRule.waitForIdle()
            clickAction("bodymap.region.${region.raw}.done")
            composeRule.waitForIdle()
        }

        assertEquals(clustered.associateWith { 6 }, readDraft().pain)
    }

    @Test
    fun touchingANewBackHotspot_marksThatRegion() {
        val readDraft = setBodyMap()
        composeRule.onNodeWithTag("bodymap.side.back").performClick()
        composeRule.waitForIdle()

        // The sacrum sits between the lower back, both hips and both buttocks.
        val region = BodyRegion.SACRUM_TAILBONE
        composeRule.onNodeWithTag("bodymap.region.${region.raw}").performClick()
        composeRule.waitForIdle()
        clickAction("daylog.severityPreset.mild")
        composeRule.waitForIdle()
        clickAction("bodymap.region.${region.raw}.done")
        composeRule.waitForIdle()

        assertEquals(mapOf(region to 3), readDraft().pain)
        assertHotspot(region, TrackingCopy.severityStateDescription(3))
    }

    @Test
    fun completingThroughTheList_setsTheSameDraftPoint_asAHotspot() {
        val readDraft = setBodyMap()
        val region = BodyRegion.BUTTOCK_LEFT // a new back-only region — reachable ONLY via the list on front

        // Open the region's severity sheet through the non-visual list, then pick "Moderate" (6).
        clickAction("bodymap.listFallback")
        composeRule.waitForIdle()
        clickAction("bodymap.list.${region.raw}")
        composeRule.waitForIdle()
        clickAction("daylog.severityPreset.moderate")
        composeRule.waitForIdle()

        // The SAME DayDraft.pain point is set (visual and non-visual paths are one).
        assertEquals(6, readDraft().pain[region])
        // And the list row's stateDescription now reflects the marked severity.
        composeRule.onNodeWithTag("bodymap.list.${region.raw}")
            .assert(hasState(TrackingCopy.severityStateDescription(6)))
    }
}
