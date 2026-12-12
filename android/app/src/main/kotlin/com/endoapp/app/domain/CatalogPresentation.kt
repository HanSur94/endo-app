// EndoApp (:app) — which catalog cases the UI OFFERS, and in what order.
//
// Kotlin port of the app-domain members the iOS enums carry on top of the shared raw values
// (`Sources/EndoApp/Domain/BodyRegion.swift` `isSuperseded` / `selectable`, and
// `Sources/EndoApp/Domain/ActivityType.swift` `pickerOrder`). On Android the app reuses the `:insights`
// enums directly, and those are a data-only mirror of `SnapshotEnums.swift` (drift-guarded), so the
// presentation rules live here as extensions rather than on the enums. Pure — no Room, no Compose.
//
// Declaration order is the PERSISTED contract and never changes: new cases are appended. The two rules
// below are what keep the UI sensible despite that.
package com.endoapp.app.domain

import com.endoapp.insights.ActivityType
import com.endoapp.insights.BodyRegion

/**
 * The three coarse 1.0 areas that a left/right pair replaces (iOS quick 261212-dar). They stay in the
 * enum, stay decodable, and stay visible wherever a day already carries one, so an earlier log never
 * loses a mark and the mark can still be changed or cleared. They are NOT offered for a new mark: no
 * hotspot on the silhouette, and the list fallback shows one only while it is marked.
 */
val BodyRegion.isSuperseded: Boolean
    get() = when (this) {
        BodyRegion.SHOULDER, BodyRegion.HIPS, BodyRegion.UPPER_THIGHS -> true
        else -> false
    }

private val selectableBodyRegions: List<BodyRegion> = BodyRegion.entries.filterNot { it.isSuperseded }

/** The areas offered for a NEW mark, in declaration order (iOS `BodyRegion.selectable`). */
val BodyRegion.Companion.selectable: List<BodyRegion> get() = selectableBodyRegions

private val activityPickerOrder: List<ActivityType> =
    ActivityType.entries.filter { it != ActivityType.OTHER } + ActivityType.OTHER

/**
 * The order the activity pickers show (iOS `ActivityType.pickerOrder`): the named types first,
 * "Something else" LAST. `entries` keeps the persisted declaration order, where `CLIMBING` had to be
 * appended after `OTHER`.
 */
val ActivityType.Companion.pickerOrder: List<ActivityType> get() = activityPickerOrder
