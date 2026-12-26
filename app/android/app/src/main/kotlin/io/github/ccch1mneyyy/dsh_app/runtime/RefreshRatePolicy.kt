package io.github.ccch1mneyyy.dsh_app.runtime

/**
 * When the window asks for the fastest display mode, from the in-app
 * refresh-rate setting and what Flutter is doing.
 *
 * Non-Samsung systems keep the 0.7 s auto release: fastest while motion frames
 * run, then back to whatever the system picks (their panels drop rates on
 * their own without a visible switch).
 *
 * Samsung (One UI) releases and re-requests the top mode on every idle stretch
 * and scroll start — a display-mode switch each time. On S25 / One UI 9 that
 * switch shows up as a hitch at the start of a scroll or animation, so auto
 * holds the fastest mode while the app is in front and releases it to One UI
 * when the app goes to the background. 「系统」 still leaves the panel entirely
 * to One UI for people who prefer its adaptive switching / battery saving.
 */
object RefreshRatePolicy {
    fun holdsMaxWhileForeground(vendor: String?): Boolean = vendor?.equals("samsung", ignoreCase = true) == true

    fun wantsMax(mode: String, foreground: Boolean, framesActive: Boolean, vendor: String?): Boolean {
        if (!foreground || mode == "system") return false
        if (mode == "max") return true
        return framesActive || holdsMaxWhileForeground(vendor)
    }
}
