package com.endoapp.app.domain

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.LocalTime

/** The greeting's hours, the same table as the iOS `GreetingTests`. */
class GreetingTest {
    @Test
    fun followsTheHour() {
        val expected = mapOf(
            0 to Greeting.NIGHT, 4 to Greeting.NIGHT, 5 to Greeting.MORNING, 11 to Greeting.MORNING,
            12 to Greeting.AFTERNOON, 17 to Greeting.AFTERNOON, 18 to Greeting.EVENING, 22 to Greeting.EVENING,
            23 to Greeting.NIGHT,
        )
        for ((hour, greeting) in expected) {
            assertEquals("$hour:00", greeting, Greeting.at(LocalTime.of(hour, 0)))
            assertEquals("$hour:59", greeting, Greeting.at(LocalTime.of(hour, 59)))
        }
    }
}
