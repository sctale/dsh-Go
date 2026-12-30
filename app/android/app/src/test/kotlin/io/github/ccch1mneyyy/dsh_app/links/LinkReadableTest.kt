package io.github.ccch1mneyyy.dsh_app.links

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LinkReadableTest {
    private val own = "io.github.ccch1mneyyy.dsh_app"

    @Test fun foreignContentUrisAreAllowed() {
        assertTrue(LinksPlugin.readableContent("content", "com.other.app.files", own))
        assertTrue(LinksPlugin.readableContent("CONTENT", "com.other.app", own))
        // A provider authority parameter does not change the owning package.
        assertTrue(LinksPlugin.readableContent("content", "com.other.app;exported=true", own))
    }

    @Test fun ownProviderAndFileUrisAreRefused() {
        assertFalse(LinksPlugin.readableContent("content", own, own))
        assertFalse(LinksPlugin.readableContent("content", "$own.files", own))
        assertFalse(LinksPlugin.readableContent("content", "$own.fileprovider", own))
        assertFalse(LinksPlugin.readableContent("file", null, own))
        assertFalse(LinksPlugin.readableContent("file", "", own))
        assertFalse(LinksPlugin.readableContent("content", null, own))
        assertFalse(LinksPlugin.readableContent("content", "", own))
        // A package whose name merely starts with ours is still another app.
        assertTrue(LinksPlugin.readableContent("content", "${own}2.files", own))
    }
}
