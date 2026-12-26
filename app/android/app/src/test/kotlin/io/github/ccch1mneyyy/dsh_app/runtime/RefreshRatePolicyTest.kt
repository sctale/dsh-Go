package io.github.ccch1mneyyy.dsh_app.runtime

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class RefreshRatePolicyTest {
    @Test fun otherVendorsKeepTheAutoIdleRelease() {
        assertTrue(RefreshRatePolicy.wantsMax("auto", foreground = true, framesActive = true, vendor = "Xiaomi"))
        assertFalse(RefreshRatePolicy.wantsMax("auto", foreground = true, framesActive = false, vendor = "Xiaomi"))
        assertFalse(RefreshRatePolicy.wantsMax("auto", foreground = true, framesActive = false, vendor = null))
        assertFalse(RefreshRatePolicy.wantsMax("auto", foreground = false, framesActive = true, vendor = "Xiaomi"))
    }

    @Test fun samsungHoldsTheTopModeWhileInFront() {
        for (vendor in listOf("samsung", "SAMSUNG", "Samsung")) {
            assertTrue(RefreshRatePolicy.wantsMax("auto", foreground = true, framesActive = false, vendor = vendor))
            assertTrue(RefreshRatePolicy.wantsMax("auto", foreground = true, framesActive = true, vendor = vendor))
            assertFalse(RefreshRatePolicy.wantsMax("auto", foreground = false, framesActive = true, vendor = vendor))
        }
    }

    @Test fun systemLeavesTheChoiceToThePanelOnEveryVendor() {
        for (vendor in listOf(null, "samsung", "Xiaomi")) {
            assertFalse(RefreshRatePolicy.wantsMax("system", foreground = true, framesActive = true, vendor = vendor))
            assertTrue(RefreshRatePolicy.wantsMax("max", foreground = true, framesActive = false, vendor = vendor))
            assertFalse(RefreshRatePolicy.wantsMax("max", foreground = false, framesActive = false, vendor = vendor))
        }
    }
}
