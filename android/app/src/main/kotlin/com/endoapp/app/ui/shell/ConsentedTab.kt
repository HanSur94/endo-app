package com.endoapp.app.ui.shell

import com.endoapp.app.content.ShellCopy

/**
 * The three consented-shell destinations (Log / Insights / Explore) — a typed enum, NEVER an `Int`
 * index. Each carries the stable [testTag] matching the iOS XCUITest ids and its [label] sourced
 * from the registered [ShellCopy]. `ConsentedTab` is referenced only inside [AppGate]'s `Consented`
 * arm (via `ConsentedShell`), so the tab surface is unconstructible pre-consent by construction.
 */
enum class ConsentedTab(val testTag: String) {
    Log("tab.log"),
    Insights("tab.insights"),
    Explore("tab.explore");

    /** Looked up on every read: an enum is built once per process, but the language can change while it runs. */
    val label: String
        get() = when (this) {
            Log -> ShellCopy.TAB_LOG
            Insights -> ShellCopy.TAB_INSIGHTS
            Explore -> ShellCopy.TAB_EXPLORE
        }
}
