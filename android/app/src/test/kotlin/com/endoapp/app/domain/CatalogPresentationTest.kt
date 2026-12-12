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
    fun activityPickerOrder_keepsSomethingElseLast() {
        // Declaration (persisted) order has CLIMBING appended AFTER OTHER...
        assertEquals(ActivityType.CLIMBING, ActivityType.entries.last())
        // ...but the pickers show the named types first and "Something else" last.
        assertEquals(
            listOf(
                ActivityType.WALKING, ActivityType.CARDIO, ActivityType.STRENGTH,
                ActivityType.YOGA_STRETCHING, ActivityType.CLIMBING, ActivityType.OTHER,
            ),
            ActivityType.pickerOrder,
        )
        assertEquals(ActivityType.entries.toSet(), ActivityType.pickerOrder.toSet())
    }
}
