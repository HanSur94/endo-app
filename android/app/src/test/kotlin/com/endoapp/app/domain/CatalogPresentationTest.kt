package com.endoapp.app.domain

import com.endoapp.insights.ActivityType
import com.endoapp.insights.BodyRegion
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The "what the UI offers, and in what order" rules that sit on top of the persisted enum order
 * (iOS `BodyRegion.isSuperseded` / `selectable` and `ActivityType.pickerOrder` parity). Pure JVM.
 */
class CatalogPresentationTest {

    @Test
    fun exactlyTheThreeCoarseAreasAreSuperseded() {
        assertEquals(
            setOf(BodyRegion.SHOULDER, BodyRegion.HIPS, BodyRegion.UPPER_THIGHS),
            BodyRegion.entries.filter { it.isSuperseded }.toSet(),
        )
    }

    @Test
    fun selectable_isEveryOtherArea_inDeclarationOrder() {
        assertEquals(33, BodyRegion.selectable.size)
        assertEquals(BodyRegion.entries.filterNot { it.isSuperseded }, BodyRegion.selectable)
        assertFalse(BodyRegion.selectable.any { it.isSuperseded })
        // The left/right pairs that replace them ARE offered.
        assertTrue(
            BodyRegion.selectable.containsAll(
                listOf(
                    BodyRegion.SHOULDER_LEFT, BodyRegion.SHOULDER_RIGHT, BodyRegion.HIP_LEFT,
                    BodyRegion.HIP_RIGHT, BodyRegion.THIGH_LEFT, BodyRegion.THIGH_RIGHT,
                ),
            ),
        )
    }

    @Test
    fun supersededAreasStayDecodable() {
        // Old logs keep their mark: the raw values still decode to the same cases.
        assertEquals(BodyRegion.SHOULDER, BodyRegion.fromRawOrNull("shoulder"))
        assertEquals(BodyRegion.HIPS, BodyRegion.fromRawOrNull("hips"))
        assertEquals(BodyRegion.UPPER_THIGHS, BodyRegion.fromRawOrNull("upperThighs"))
    }

    @Test
    fun activityPickerOrder_matchesIos_andKeepsSomethingElseLast() {
        // Declaration (persisted) order has every later case appended AFTER OTHER...
        assertEquals(4, ActivityType.entries.indexOf(ActivityType.OTHER))
        assertEquals(ActivityType.WATER_SPORTS, ActivityType.entries.last())
        // ...but the pickers show the iOS `pickerOrder`: everyday movement, gym and studio, sports,
        // and "Something else" last.
        assertEquals(
            listOf(
                "walking", "hiking", "running", "cycling", "swimming",
                "cardio", "strength", "yogaStretching", "pilates", "pelvicFloor",
                "dancing", "climbing", "teamSports", "racketSports", "martialArts",
                "horseRiding", "winterSports", "waterSports",
                "other",
            ),
            ActivityType.pickerOrder.map { it.raw },
        )
        assertEquals(ActivityType.OTHER, ActivityType.pickerOrder.last())
    }

    @Test
    fun activityPickerOrder_isAPermutationOfEveryType() {
        // A case added to the enum but forgotten in the picker order fails here.
        assertEquals(19, ActivityType.entries.size)
        assertEquals(ActivityType.entries.size, ActivityType.pickerOrder.size)
        assertEquals(ActivityType.entries.toSet(), ActivityType.pickerOrder.toSet())
    }
}
