package com.stepup.android

import com.stepup.android.domain.PartyLocationConsent
import com.stepup.android.domain.RecordingOwner
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.*
import org.junit.Test
import org.w3c.dom.Element

class RunPrivacyTest {
    private val source = listOf(File("src/main"), File("app/src/main")).first { it.isDirectory }

    @Test fun sharingRequiresExplicitConsentFromCurrentAccount() {
        val a = RecordingOwner.account("a")
        val b = RecordingOwner.account("b")
        assertTrue(PartyLocationConsent.appliesTo(a, a))
        assertFalse(PartyLocationConsent.appliesTo(b, a))
        assertFalse(PartyLocationConsent.appliesTo(a, null))
        assertFalse(PartyLocationConsent.appliesTo(a, "true"))
        for (invalid in listOf(RecordingOwner.GUEST, RecordingOwner.LEGACY, RecordingOwner.account(""), "")) {
            assertFalse(PartyLocationConsent.appliesTo(invalid, invalid))
        }
    }

    @Test fun backupAndDeviceTransferExcludePrivateFiles() {
        val parser = DocumentBuilderFactory.newInstance().newDocumentBuilder()
        val manifest = parser.parse(source.resolve("AndroidManifest.xml"))
        val app = manifest.getElementsByTagName("application").item(0) as Element
        assertEquals("false", app.getAttribute("android:allowBackup"))
        assertEquals("@xml/backup_rules", app.getAttribute("android:fullBackupContent"))
        assertEquals("@xml/data_extraction_rules", app.getAttribute("android:dataExtractionRules"))
        fun checkRules(xml: String, section: String) {
            val doc = parser.parse(source.resolve("res/xml/$xml.xml"))
            val rules = doc.getElementsByTagName(section).item(0) as Element
            val blocks = rules.getElementsByTagName("exclude")
            val blocked = (0 until blocks.length).map { blocks.item(it) as Element }
                .filter { it.getAttribute("path") == "." }.map { it.getAttribute("domain") }.toSet()
            assertEquals(section, setOf("root", "file", "database", "sharedpref", "external",
                "device_root", "device_file", "device_database", "device_sharedpref"), blocked)
        }
        checkRules("backup_rules", "full-backup-content")
        checkRules("data_extraction_rules", "cloud-backup")
        checkRules("data_extraction_rules", "device-transfer")
    }
}
