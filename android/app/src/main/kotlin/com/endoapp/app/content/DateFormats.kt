// Date formats that follow the app language (issue #52). The pattern is a string resource, so German
// gets "5. Dez." where English gets "Dec 5", and month and weekday names come from the same locale as
// the rest of the copy.
package com.endoapp.app.content

import androidx.annotation.StringRes
import com.endoapp.app.R
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

object DateFormats {

    /** "Dec 5" / "5. Dez." */
    val monthDay: DateTimeFormatter get() = of(R.string.date_pattern_month_day)

    /** "December 5" / "5. Dezember" (screen-reader labels). */
    val monthDayLong: DateTimeFormatter get() = of(R.string.date_pattern_month_day_long)

    /** "Sat, Dec 5" / "Sa., 5. Dez." */
    val weekdayMonthDay: DateTimeFormatter get() = of(R.string.date_pattern_weekday_month_day)

    /** "Sat, Dec 5, 2026" / "Sa., 5. Dez. 2026" */
    val weekdayMonthDayYear: DateTimeFormatter get() = of(R.string.date_pattern_weekday_month_day_year)

    /** "Dec 5, 2026" / "5. Dez. 2026" */
    val monthDayYear: DateTimeFormatter get() = of(R.string.date_pattern_month_day_year)

    /** "December 2026" / "Dezember 2026" (the calendar's month title). */
    val monthYear: DateTimeFormatter get() = of(R.string.date_pattern_month_year)

    /** "Saturday, December 5" / "Samstag, 5. Dezember" (the spoken label of a calendar day). */
    val weekdayMonthDayFull: DateTimeFormatter get() = of(R.string.date_pattern_weekday_month_day_full)

    /** The platform's medium date for the app language. */
    val medium: DateTimeFormatter
        get() = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(AppStrings.locale)

    private fun of(@StringRes pattern: Int): DateTimeFormatter =
        DateTimeFormatter.ofPattern(AppStrings.get(pattern), AppStrings.locale)
}
