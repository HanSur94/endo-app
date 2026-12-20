package com.endoapp.app

import android.app.Application
import android.content.res.Configuration
import com.endoapp.app.content.AppStrings

/**
 * The `:app` [Application] — the composition-root lifetime holder (mirrors the iOS app object). It
 * builds ONE [AppDependencies] in [onCreate] and exposes it to [MainActivity]. No work beyond wiring
 * the dependency graph; the consent DataStore + StateFlow it constructs live for the whole process.
 */
class App : Application() {

    /** The single composition root, built in [onCreate]. */
    lateinit var dependencies: AppDependencies
        private set

    override fun onCreate() {
        super.onCreate()
        // Copy and the insights language follow the app's resources (issue #52). First, so nothing reads
        // copy before it is there.
        AppStrings.install(this)
        dependencies = AppDependencies(this)
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        AppStrings.install(this)
    }
}
