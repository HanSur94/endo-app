// EndoApp (:app) — the plain values behind Home: the greeting for the time of day, and what one day of
// the history shows. Kotlin port of the iOS `Greeting` and `HomeDaySummary`.
package com.endoapp.app.domain

import com.endoapp.insights.FlowIntensity
import java.time.LocalTime

/** Which greeting fits the hour. [NIGHT] is a plain "Hello": nobody is greeted "good night" on opening the app. */
enum class Greeting {
    MORNING, AFTERNOON, EVENING, NIGHT;

    companion object {
        fun at(time: LocalTime): Greeting = when (time.hour) {
            in 5..11 -> MORNING
            in 12..17 -> AFTERNOON
            in 18..22 -> EVENING
            else -> NIGHT
        }
    }
}

/** What the history shows for one logged day. All empty = a day with nothing but its note or other values. */
data class HomeDaySummary(
    val symptomCount: Int = 0,
    /** The flow logged by hand; an imported flow only shows as the source badge. */
    val flow: FlowIntensity? = null,
    val feelingCount: Int = 0,
    /** Whether any value of the day came from Health Connect. */
    val fromHealthConnect: Boolean = false,
)

/** The day summaries of the history. A failed read is said, never shown as an empty day. */
sealed interface HomeHistory {
    data object Loading : HomeHistory
    data object Failed : HomeHistory

    /** Keyed by epoch day. A logged day without an entry has nothing to count. */
    data class Loaded(val byDay: Map<Long, HomeDaySummary>) : HomeHistory
}
