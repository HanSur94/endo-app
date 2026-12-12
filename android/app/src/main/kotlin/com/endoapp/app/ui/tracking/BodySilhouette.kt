// EndoApp (:app) — the BodyMap silhouette geometry (SYMP-02, Plan 20-03). A Compose [Path] human
// silhouette authored in a 200×440 view-box plus the hotspot-center table (verbatim from the iOS
// `BodyMapView.hotspotCenter`) and the front/back region lists.
//
// The GEOMETRY is NOT the load-bearing contract — the accessibility contract ([BodyMapView]'s per-region
// focusable ≥48dp semantics + the list fallback) is. The hotspot centers + side lists are part of the
// parity surface, and the outline is the iOS `BodySilhouette.bodyPath` transcribed cubic-for-cubic so
// those centers land on the same anatomy on both platforms.
//
// FINER AREAS (iOS quick 261212-dar): 19 front + 14 back hotspots. The three coarse 1.0 areas a
// left/right pair replaces ([isSuperseded]) get NO hotspot; a day that already carries one keeps it in
// the marked summary and in [BodySilhouette.listRegions].
package com.endoapp.app.ui.tracking

import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import com.endoapp.app.domain.isSuperseded
import com.endoapp.insights.BodyRegion

/** Which silhouette side a hotspot belongs to. Front and back share one silhouette; only the set differs. */
enum class BodySide { FRONT, BACK }

/** A single hotspot: its [region], normalized center ([x], [y] in the 0..1 view-box), and its [side]. */
data class BodyHotspot(val region: BodyRegion, val x: Float, val y: Float, val side: BodySide)

/**
 * The silhouette geometry + the hotspot table. Centers are VERBATIM from the iOS `hotspotCenter` table;
 * [frontRegions] / [backRegions] are the iOS lists, top to bottom (the SYMP-02 hotspot focus order).
 * "Left" is the viewer's left on screen, on BOTH sides (`LOWER_QUADRANT_LEFT` sits at x < 100).
 */
object BodySilhouette {

    /** Author view-box width (normalized coords scale to the rendered size). */
    const val VIEW_W: Float = 200f

    /** Author view-box height. */
    const val VIEW_H: Float = 440f

    /** The aspect ratio the [BodyMapView] Canvas preserves. */
    const val ASPECT: Float = VIEW_W / VIEW_H

    /** Front-facing hotspots, top to bottom (19). */
    val frontRegions: List<BodyRegion> = listOf(
        BodyRegion.HEAD, BodyRegion.SHOULDER_LEFT, BodyRegion.SHOULDER_RIGHT, BodyRegion.CHEST_DIAPHRAGM,
        BodyRegion.RIBS_LEFT, BodyRegion.RIBS_RIGHT, BodyRegion.UPPER_ABDOMEN, BodyRegion.MID_ABDOMEN,
        BodyRegion.LOWER_QUADRANT_LEFT, BodyRegion.LOWER_QUADRANT_RIGHT, BodyRegion.LOWER_ABDOMEN_PELVIS,
        BodyRegion.BLADDER, BodyRegion.GROIN_LEFT, BodyRegion.GROIN_RIGHT, BodyRegion.PELVIC_FLOOR,
        BodyRegion.THIGH_LEFT, BodyRegion.THIGH_RIGHT, BodyRegion.LOWER_LEG_LEFT, BodyRegion.LOWER_LEG_RIGHT,
    )

    /** Back-facing hotspots, top to bottom (14). */
    val backRegions: List<BodyRegion> = listOf(
        BodyRegion.NECK, BodyRegion.UPPER_BACK, BodyRegion.MID_BACK, BodyRegion.FLANK_LEFT,
        BodyRegion.FLANK_RIGHT, BodyRegion.LOWER_BACK, BodyRegion.SACRUM_TAILBONE, BodyRegion.HIP_LEFT,
        BodyRegion.HIP_RIGHT, BodyRegion.BUTTOCK_LEFT, BodyRegion.BUTTOCK_RIGHT, BodyRegion.RECTAL_BOWEL,
        BodyRegion.BACK_THIGH_LEFT, BodyRegion.BACK_THIGH_RIGHT,
    )

    /**
     * The anatomical center of [region] in the 200×440 view box (x, y), verbatim from iOS. EXHAUSTIVE
     * over every case, so the compiler proves each region is placed. Neighbouring centers are at least
     * 26 view-box units apart. The superseded areas keep their 1.0 centers for completeness; they get
     * no hotspot ([frontRegions] / [backRegions] leave them out).
     */
    fun viewBoxCenter(region: BodyRegion): Pair<Float, Float> = when (region) {
        // FRONT
        BodyRegion.HEAD -> 100f to 26f
        BodyRegion.SHOULDER_LEFT -> 62f to 78f
        BodyRegion.SHOULDER_RIGHT -> 138f to 78f
        BodyRegion.CHEST_DIAPHRAGM -> 100f to 106f
        BodyRegion.RIBS_LEFT -> 78f to 128f
        BodyRegion.RIBS_RIGHT -> 122f to 128f
        BodyRegion.UPPER_ABDOMEN -> 100f to 146f
        BodyRegion.MID_ABDOMEN -> 100f to 172f
        BodyRegion.LOWER_QUADRANT_LEFT -> 74f to 192f
        BodyRegion.LOWER_QUADRANT_RIGHT -> 126f to 192f
        BodyRegion.LOWER_ABDOMEN_PELVIS -> 100f to 198f
        BodyRegion.BLADDER -> 100f to 224f
        BodyRegion.GROIN_LEFT -> 74f to 232f
        BodyRegion.GROIN_RIGHT -> 126f to 232f
        BodyRegion.PELVIC_FLOOR -> 100f to 250f
        BodyRegion.THIGH_LEFT -> 82f to 292f
        BodyRegion.THIGH_RIGHT -> 118f to 292f
        BodyRegion.LOWER_LEG_LEFT -> 84f to 372f
        BodyRegion.LOWER_LEG_RIGHT -> 116f to 372f
        // BACK
        BodyRegion.NECK -> 100f to 54f
        BodyRegion.UPPER_BACK -> 100f to 92f
        BodyRegion.MID_BACK -> 100f to 128f
        BodyRegion.FLANK_LEFT -> 74f to 154f
        BodyRegion.FLANK_RIGHT -> 126f to 154f
        BodyRegion.LOWER_BACK -> 100f to 166f
        BodyRegion.SACRUM_TAILBONE -> 100f to 202f
        BodyRegion.HIP_LEFT -> 70f to 212f
        BodyRegion.HIP_RIGHT -> 130f to 212f
        BodyRegion.BUTTOCK_LEFT -> 80f to 238f
        BodyRegion.BUTTOCK_RIGHT -> 120f to 238f
        BodyRegion.RECTAL_BOWEL -> 100f to 256f
        BodyRegion.BACK_THIGH_LEFT -> 82f to 296f
        BodyRegion.BACK_THIGH_RIGHT -> 118f to 296f
        // SUPERSEDED (no hotspot)
        BodyRegion.SHOULDER -> 100f to 68f
        BodyRegion.UPPER_THIGHS -> 100f to 262f
        BodyRegion.HIPS -> 100f to 196f
    }

    private fun hotspot(region: BodyRegion, side: BodySide): BodyHotspot {
        val (x, y) = viewBoxCenter(region)
        return BodyHotspot(region, x / VIEW_W, y / VIEW_H, side)
    }

    /** Every hotspot (front, then back) with its center normalized to the 0..1 view box. */
    val hotspots: List<BodyHotspot> =
        frontRegions.map { hotspot(it, BodySide.FRONT) } + backRegions.map { hotspot(it, BodySide.BACK) }

    /** The hotspots of [side], top to bottom (the SYMP-02 hotspot focus order). */
    fun hotspotsFor(side: BodySide): List<BodyHotspot> = hotspots.filter { it.side == side }

    /**
     * The list fallback's rows: every area offered for a new mark (front, then back), plus any
     * superseded area this day already carries in [pain] — so nothing marked is ever unreachable, and
     * a superseded area is never offered for a new mark.
     */
    fun listRegions(pain: Map<BodyRegion, Int?>): List<BodyRegion> =
        frontRegions + backRegions +
            BodyRegion.entries.filter { it.isSuperseded && pain.containsKey(it) }

    /**
     * Build the silhouette outline [Path] scaled to [size] (aspect preserved by the caller). The
     * gender-neutral figure of the approved design: the iOS `BodySilhouette.bodyPath`, transcribed
     * cubic-for-cubic in the 200×440 view box. Front and back share it. Decorative — the hotspots
     * carry the meaning.
     */
    fun path(size: Size): Path {
        val sx = size.width / VIEW_W
        val sy = size.height / VIEW_H
        return Path().apply {
            // Head: an ellipse (rx 21, ry 23) centered at (100, 26).
            addOval(Rect(left = 79f * sx, top = 3f * sy, right = 121f * sx, bottom = 49f * sy))

            // Torso + arms + legs: one closed cubic outline, starting at the left of the neck.
            fun curve(c1x: Float, c1y: Float, c2x: Float, c2y: Float, x: Float, y: Float) =
                cubicTo(c1x * sx, c1y * sy, c2x * sx, c2y * sy, x * sx, y * sy)
            moveTo(92f * sx, 46f * sy)
            curve(92f, 54f, 88f, 59f, 78f, 62f)
            curve(60f, 67f, 50f, 76f, 47f, 92f)       // viewer-left top of the arm
            curve(45f, 104f, 44f, 122f, 42f, 144f)
            curve(40f, 164f, 38f, 186f, 36f, 204f)
            curve(35f, 214f, 39f, 220f, 45f, 220f)    // viewer-left hand
            curve(51f, 220f, 54f, 214f, 55f, 204f)
            curve(57f, 186f, 60f, 164f, 62f, 146f)
            curve(63f, 132f, 64f, 120f, 65f, 108f)
            curve(66f, 102f, 68f, 98f, 70f, 100f)     // viewer-left underarm
            curve(69f, 118f, 68f, 134f, 70f, 150f)
            curve(71f, 162f, 67f, 174f, 65f, 190f)    // waist
            curve(63f, 206f, 64f, 220f, 66f, 236f)    // viewer-left hip
            curve(68f, 260f, 70f, 286f, 72f, 310f)
            curve(73f, 330f, 74f, 352f, 75f, 372f)
            curve(76f, 392f, 76f, 406f, 75f, 416f)
            curve(74f, 424f, 78f, 428f, 85f, 428f)    // viewer-left foot
            curve(92f, 428f, 95f, 424f, 95f, 416f)
            curve(95f, 400f, 96f, 380f, 98f, 272f)
            curve(99f, 260f, 100f, 252f, 100f, 248f)  // crotch
            curve(100f, 252f, 101f, 260f, 102f, 272f)
            curve(103f, 300f, 104f, 330f, 104f, 360f)
            curve(104f, 380f, 105f, 400f, 105f, 416f)
            curve(105f, 424f, 108f, 428f, 115f, 428f) // viewer-right foot
            curve(122f, 428f, 126f, 424f, 125f, 416f)
            curve(124f, 406f, 124f, 392f, 125f, 372f)
            curve(126f, 352f, 127f, 330f, 128f, 310f)
            curve(130f, 286f, 132f, 260f, 134f, 236f) // viewer-right hip
            curve(136f, 220f, 137f, 206f, 135f, 190f)
            curve(133f, 174f, 129f, 162f, 130f, 150f)
            curve(132f, 134f, 131f, 118f, 130f, 100f) // viewer-right underarm
            curve(132f, 98f, 134f, 102f, 135f, 108f)
            curve(136f, 120f, 137f, 132f, 138f, 146f)
            curve(140f, 164f, 143f, 186f, 145f, 204f)
            curve(146f, 214f, 149f, 220f, 155f, 220f) // viewer-right hand
            curve(161f, 220f, 165f, 214f, 164f, 204f)
            curve(162f, 186f, 160f, 164f, 158f, 144f)
            curve(156f, 122f, 155f, 104f, 153f, 92f)
            curve(150f, 76f, 140f, 67f, 122f, 62f)    // viewer-right top of the arm
            curve(112f, 59f, 108f, 54f, 108f, 46f)
            close()
        }
    }
}
