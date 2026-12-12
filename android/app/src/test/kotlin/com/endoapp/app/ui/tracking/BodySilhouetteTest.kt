package com.endoapp.app.ui.tracking

import com.endoapp.app.domain.isSuperseded
import com.endoapp.app.domain.selectable
import com.endoapp.insights.BodyRegion
import kotlin.math.hypot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The body-map placement table (iOS `BodyMapView.hotspotCenter` / `frontRegions` / `backRegions`
 * parity, quick 261212-dar). Pure JVM — no Compose runtime needed for the table itself.
 */
class BodySilhouetteTest {

    @Test
    fun frontAndBack_coverEverySelectableAreaOnce_andNoSupersededOne() {
        assertEquals(19, BodySilhouette.frontRegions.size)
        assertEquals(14, BodySilhouette.backRegions.size)
        val all = BodySilhouette.frontRegions + BodySilhouette.backRegions
        assertEquals("an area sits on exactly one side", all.size, all.toSet().size)
        assertEquals(BodyRegion.selectable.toSet(), all.toSet())
        assertFalse("a superseded area gets no hotspot", all.any { it.isSuperseded })
        assertEquals(all, BodySilhouette.hotspots.map { it.region })
        assertEquals(BodySilhouette.frontRegions, BodySilhouette.hotspotsFor(BodySide.FRONT).map { it.region })
        assertEquals(BodySilhouette.backRegions, BodySilhouette.hotspotsFor(BodySide.BACK).map { it.region })
    }

    @Test
    fun centers_areTheIosViewBoxPoints_normalized() {
        fun center(region: BodyRegion) = BodySilhouette.hotspots.first { it.region == region }
        // New areas.
        assertEquals(100f / 200f, center(BodyRegion.HEAD).x, 1e-6f)
        assertEquals(26f / 440f, center(BodyRegion.HEAD).y, 1e-6f)
        assertEquals(62f / 200f, center(BodyRegion.SHOULDER_LEFT).x, 1e-6f)
        assertEquals(78f / 440f, center(BodyRegion.SHOULDER_LEFT).y, 1e-6f)
        assertEquals(126f / 200f, center(BodyRegion.GROIN_RIGHT).x, 1e-6f)
        assertEquals(232f / 440f, center(BodyRegion.GROIN_RIGHT).y, 1e-6f)
        assertEquals(100f to 202f, BodySilhouette.viewBoxCenter(BodyRegion.SACRUM_TAILBONE))
        assertEquals(118f to 296f, BodySilhouette.viewBoxCenter(BodyRegion.BACK_THIGH_RIGHT))
        // 1.0 areas that moved.
        assertEquals(100f to 106f, BodySilhouette.viewBoxCenter(BodyRegion.CHEST_DIAPHRAGM))
        assertEquals(100f to 198f, BodySilhouette.viewBoxCenter(BodyRegion.LOWER_ABDOMEN_PELVIS))
        assertEquals(74f to 192f, BodySilhouette.viewBoxCenter(BodyRegion.LOWER_QUADRANT_LEFT))
        assertEquals(126f to 192f, BodySilhouette.viewBoxCenter(BodyRegion.LOWER_QUADRANT_RIGHT))
        assertEquals(100f to 224f, BodySilhouette.viewBoxCenter(BodyRegion.BLADDER))
        assertEquals(100f to 166f, BodySilhouette.viewBoxCenter(BodyRegion.LOWER_BACK))
        assertEquals(100f to 256f, BodySilhouette.viewBoxCenter(BodyRegion.RECTAL_BOWEL))
        // Every area (superseded included) has a center inside the view box.
        BodyRegion.entries.forEach { region ->
            val (x, y) = BodySilhouette.viewBoxCenter(region)
            assertTrue("${region.raw} x", x > 0f && x < BodySilhouette.VIEW_W)
            assertTrue("${region.raw} y", y > 0f && y < BodySilhouette.VIEW_H)
        }
    }

    @Test
    fun left_isTheViewersLeft_onBothSides() {
        BodySilhouette.hotspots.forEach { hotspot ->
            if (hotspot.region.raw.endsWith("Left")) {
                assertTrue("${hotspot.region.raw} must sit left of the midline", hotspot.x < 0.5f)
            }
            if (hotspot.region.raw.endsWith("Right")) {
                assertTrue("${hotspot.region.raw} must sit right of the midline", hotspot.x > 0.5f)
            }
        }
    }

    @Test
    fun neighbouringCenters_onOneSide_areAtLeast26ViewBoxUnitsApart() {
        for (side in BodySide.entries) {
            val regions = if (side == BodySide.FRONT) BodySilhouette.frontRegions else BodySilhouette.backRegions
            for (i in regions.indices) {
                for (j in i + 1 until regions.size) {
                    val (ax, ay) = BodySilhouette.viewBoxCenter(regions[i])
                    val (bx, by) = BodySilhouette.viewBoxCenter(regions[j])
                    val distance = hypot((ax - bx).toDouble(), (ay - by).toDouble())
                    assertTrue(
                        "${regions[i].raw} and ${regions[j].raw} are only $distance apart",
                        distance >= 26.0,
                    )
                }
            }
        }
    }

    @Test
    fun listRegions_offersOnlySelectableAreas_plusSupersededOnesAlreadyMarked() {
        val offered = BodySilhouette.frontRegions + BodySilhouette.backRegions

        // Nothing marked: the superseded areas are not offered.
        assertEquals(offered, BodySilhouette.listRegions(emptyMap()))

        // A day that already carries superseded marks keeps them reachable (a null severity is still a
        // mark); a superseded area that is NOT marked stays out.
        val pain = mapOf(
            BodyRegion.HIPS to 4,
            BodyRegion.UPPER_THIGHS to null,
            BodyRegion.HEAD to 2,
        )
        assertEquals(
            offered + listOf(BodyRegion.HIPS, BodyRegion.UPPER_THIGHS),
            BodySilhouette.listRegions(pain),
        )
    }
}
