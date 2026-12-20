package com.endoapp.app.content

import com.endoapp.insights.ActivityType
import com.endoapp.insights.BodyRegion
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * Label-table coverage for the two catalogs the UI indexes with `getValue` (a missing entry would
 * throw at render time). The forbidden-substring scan itself is [CopyAuditTest]'s job — these maps are
 * registered in [TrackingCopy.auditableStrings].
 */
// Runs under Robolectric because the copy is read from the string resources (issue #52).
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class TrackingCopyLabelsTest {

    @Test
    fun everyBodyRegionHasADistinctLabel() {
        assertEquals(BodyRegion.entries.toSet(), TrackingCopy.bodyRegionLabels.keys)
        assertEquals(
            "two areas must never read the same",
            TrackingCopy.bodyRegionLabels.size,
            TrackingCopy.bodyRegionLabels.values.toSet().size,
        )
    }

    @Test
    fun finerAreaLabels_mirrorTheIosPlainLabels() {
        assertEquals("Head", TrackingCopy.bodyRegionLabels[BodyRegion.HEAD])
        assertEquals("Upper abdomen / stomach", TrackingCopy.bodyRegionLabels[BodyRegion.UPPER_ABDOMEN])
        assertEquals("Around the navel", TrackingCopy.bodyRegionLabels[BodyRegion.MID_ABDOMEN])
        assertEquals("Pelvic floor / genital area", TrackingCopy.bodyRegionLabels[BodyRegion.PELVIC_FLOOR])
        assertEquals("Sacrum / tailbone", TrackingCopy.bodyRegionLabels[BodyRegion.SACRUM_TAILBONE])
        assertEquals("Left thigh (front)", TrackingCopy.bodyRegionLabels[BodyRegion.THIGH_LEFT])
        assertEquals("Right thigh (back)", TrackingCopy.bodyRegionLabels[BodyRegion.BACK_THIGH_RIGHT])
        assertEquals("Left lower leg", TrackingCopy.bodyRegionLabels[BodyRegion.LOWER_LEG_LEFT])
    }

    @Test
    fun theShoulderPair_isRewordedOffTheImperativeSubstring() {
        // The iOS labels "Left shoulder" / "Right shoulder" contain the imperative "should", which the
        // Android substring gate forbids (same collision the 1.0 SHOULDER label already dodges).
        listOf(BodyRegion.SHOULDER, BodyRegion.SHOULDER_LEFT, BodyRegion.SHOULDER_RIGHT).forEach { region ->
            assertFalse(TrackingCopy.bodyRegionLabels.getValue(region).lowercase().contains("should"))
        }
    }

    @Test
    fun everyActivityTypeHasALabel_includingClimbing() {
        assertEquals(ActivityType.entries.toSet(), TrackingCopy.activityTypeLabels.keys)
        assertEquals("Climbing / bouldering", TrackingCopy.activityTypeLabels[ActivityType.CLIMBING])
        assertEquals("Something else", TrackingCopy.activityTypeLabels[ActivityType.OTHER])
    }

    @Test
    fun activityTypeLabels_matchTheIosPlainLabels() {
        // `Sources/EndoApp/Domain/ActivityType.swift` `plainLabel`, verbatim, in declaration order.
        assertEquals(
            listOf(
                "Walking", "Cardio", "Strength", "Yoga / stretching", "Something else",
                "Climbing / bouldering", "Running", "Cycling", "Swimming", "Hiking", "Pilates",
                "Pelvic floor exercises", "Dancing", "Team sports", "Racket sports", "Martial arts",
                "Horse riding", "Skiing / snowboarding", "Rowing / paddling",
            ),
            ActivityType.entries.map { TrackingCopy.activityTypeLabels.getValue(it) },
        )
        // No two types share a label (the report and the pickers show the label alone).
        assertEquals(ActivityType.entries.size, TrackingCopy.activityTypeLabels.values.toSet().size)
    }
}
