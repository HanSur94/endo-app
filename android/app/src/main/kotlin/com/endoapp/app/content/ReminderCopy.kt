// The registered user-facing copy for the Phase-20 daily check-in reminder — a new `AuditableCopy`
// source in `:app`, appended to [CopyAuditRegistry.sources] in the SAME change (the LOAD-BEARING RULE,
// CLAUDE.md / MEMORY `endo-copy-audit-substring-gate`), so `CopyAuditTest` scans it from birth.
//
// SUBSTRING-GATE NEAR-MISS (extends the Plan-04 "taken" ⊃ "take" reword): the CopyAudit scan is a
// case-insensitive SUBSTRING match against `ClaimsPolicy`. The UI-SPEC §7 specified the quiet-hours
// bound labels as "Quiet hours start" / "Quiet hours end" — but "start" is a forbidden IMPERATIVE
// token ("Quiet hours start" ⊃ "start"), so it would fail `CopyAuditTest`. They are reworded here to
// the range register "Quiet hours from" / "Quiet hours until" (both substring-clean), which reads
// naturally for a start/end time range. Documented as a Rule-1 deviation in the SUMMARY.
//
// Every remaining string is transcribed VERBATIM from UI-SPEC §7 and re-scanned clean (no causal /
// imperative / alarmist / gendered / precision substring). The notification content is DELIBERATELY
// generic — no symptom / flare / streak wording (a lock screen is semi-public, threat T-20-02c).
package com.endoapp.app.content

import com.endoapp.app.R

/**
 * The fixed reminder strings rendered by the Settings reminders section, the notification, and the one
 * notification channel. Exposed as named constants so each site references a single source, and
 * collected in [auditableStrings] for the `CopyAudit` substring scan.
 */
object ReminderCopy : AuditableCopy {

    // --- Settings reminders section ---

    /** Reminders section header. */
    val REMINDERS: String get() = str(R.string.reminder_reminders)

    /** Master toggle label. */
    val DAILY_REMINDERS: String get() = str(R.string.reminder_daily_reminders)

    /** Reminder-time row label. */
    val REMINDER_TIME: String get() = str(R.string.reminder_reminder_time)

    /** Add-a-time action label. */
    val ADD_A_TIME: String get() = str(R.string.reminder_add_a_time)

    /** The time-picker confirm — the picker always SETS (replaces) a time, so "Add" would mislead. */
    val SAVE_TIME: String get() = str(R.string.reminder_save_time)

    /** Quiet-hours toggle label. */
    val QUIET_HOURS: String get() = str(R.string.reminder_quiet_hours)

    /**
     * Quiet-hours window START picker label. Reworded off the UI-SPEC §7 "Quiet hours start" because
     * "start" ⊃ the forbidden imperative "start"; "from" carries the same meaning, substring-clean.
     */
    val QUIET_HOURS_FROM: String get() = str(R.string.reminder_quiet_hours_from)

    /**
     * Quiet-hours window END picker label. Reworded off the UI-SPEC §7 "Quiet hours end" for parallel
     * range wording with [QUIET_HOURS_FROM]; "until" is substring-clean.
     */
    val QUIET_HOURS_UNTIL: String get() = str(R.string.reminder_quiet_hours_until)

    /** Footer shown when reminders are ON. */
    val REMINDERS_ON_FOOTER: String get() = str(R.string.reminder_reminders_on_footer)

    /** Footer shown when reminders are OFF. */
    val REMINDERS_OFF_FOOTER: String get() = str(R.string.reminder_reminders_off_footer)

    /** The calm line shown when notification permission was denied. */
    val DENIED: String get() = str(R.string.reminder_denied)

    /** The action that deep-links to the app's OS notification settings (the denied-state escape). */
    val OPEN_SETTINGS: String get() = str(R.string.reminder_open_settings)

    // --- Notification + channel (the only notification surface) ---

    /** Notification title (generic; no health wording). */
    /** The time picker's dismiss action. */
    val CANCEL: String get() = str(R.string.reminder_cancel)

    val NOTIFICATION_TITLE: String get() = str(R.string.reminder_notification_title)

    /** Notification body (generic; no health wording). */
    val NOTIFICATION_BODY: String get() = str(R.string.reminder_notification_body)

    /** The single notification channel's user-visible name. */
    val CHANNEL_NAME: String get() = str(R.string.reminder_channel_name)

    /** The single notification channel's user-visible description. */
    val CHANNEL_DESCRIPTION: String get() = str(R.string.reminder_channel_description)

    override val auditableStrings: List<String> get() = listOf(
        REMINDERS,
        DAILY_REMINDERS,
        REMINDER_TIME,
        ADD_A_TIME,
        SAVE_TIME,
        QUIET_HOURS,
        QUIET_HOURS_FROM,
        QUIET_HOURS_UNTIL,
        REMINDERS_ON_FOOTER,
        REMINDERS_OFF_FOOTER,
        DENIED,
        OPEN_SETTINGS,
        NOTIFICATION_TITLE,
        CANCEL,
        NOTIFICATION_BODY,
        CHANNEL_NAME,
        CHANNEL_DESCRIPTION,
    )
}
