// Where the app's copy comes from (issue #52): `res/values/strings.xml` (English, the source language)
// and `res/values-de/strings.xml` (German).
//
// The copy objects in this package (`ShellCopy`, `TrackingCopy`, ...) keep their names and members, but
// each member is now a getter that reads a string resource through [AppStrings]. A composable or a test
// that says `CheckInCopy.DONE` therefore gets the text in the language the app is running in, and the
// tests that compare the screen with the copy object keep working in every language.
//
// WHY A PROCESS-WIDE HOLDER AND NOT `stringResource(...)` AT EVERY CALL SITE: the copy is also read
// outside composition (the PDF report, the reminder notification, view-model messages, the audits), and
// several hundred test assertions name the copy objects. One resolver keeps one source for all of them.
// A language change recreates the activity, so every composable reads the getters again.
package com.endoapp.app.content

import android.content.Context
import android.content.res.Configuration
import android.content.res.Resources
import androidx.annotation.PluralsRes
import androidx.annotation.StringRes
import com.endoapp.insights.InsightLanguage
import java.util.Locale

object AppStrings {

    @Volatile
    private var resources: Resources? = null

    /** The same resources, in the language of the TEXTS (see [quantity]). */
    @Volatile
    private var pluralResources: Resources? = null

    /**
     * Point the copy at [context]'s resources and set the insights engine's language to match. Called
     * from `App.onCreate`, again when the configuration changes, and from each activity (an activity can
     * carry a per-app language the process configuration does not have yet).
     */
    fun install(context: Context) {
        resources = context.resources
        val textConfiguration = Configuration(context.resources.configuration)
        textConfiguration.setLocale(Locale.forLanguageTag(languageTag))
        pluralResources = context.createConfigurationContext(textConfiguration).resources
        InsightLanguage.appDefault = insightLanguage
    }

    /** The locale the installed resources resolve for. English before [install]. */
    val locale: Locale
        get() = resources?.configuration?.locales?.takeIf { !it.isEmpty }?.get(0) ?: Locale.ENGLISH

    /** The language the insights engine writes in: German for a German locale, English otherwise. */
    val insightLanguage: InsightLanguage
        get() = if (languageTag == "de") InsightLanguage.DE else InsightLanguage.EN

    /**
     * The language the STRING RESOURCES resolve to ("en" or "de"), read from the resources themselves, so
     * a French device (which falls back to the English strings) reports "en".
     */
    val languageTag: String
        get() = resources?.getString(com.endoapp.app.R.string.app_language_tag) ?: "en"

    fun get(@StringRes id: Int): String = installed().getString(id)

    fun get(@StringRes id: Int, vararg args: Any): String = installed().getString(id, *args)

    /**
     * The form of [id] for [count], with the count filled in ("1 day" / "3 days").
     *
     * Android picks the form by the rules of the DEVICE language. On a Russian phone, which gets the
     * English texts, 21 would count as "one" and read "21 day"; so the form is picked by the rules of the
     * language the text is written in.
     */
    fun quantity(@PluralsRes id: Int, count: Int): String =
        (pluralResources ?: installed()).getQuantityString(id, count, count)

    private fun installed(): Resources = resources ?: error(
        "AppStrings is not installed. App.onCreate installs it; a unit test that reads copy has to run " +
            "under Robolectric (@RunWith(RobolectricTestRunner::class)) so the application exists.",
    )
}

/** Shorthand for the copy objects of this package. */
internal fun str(@StringRes id: Int): String = AppStrings.get(id)

internal fun str(@StringRes id: Int, vararg args: Any): String = AppStrings.get(id, *args)

/** Shorthand for a counted text; see [AppStrings.quantity]. */
internal fun plural(@PluralsRes id: Int, count: Int): String = AppStrings.quantity(id, count)
