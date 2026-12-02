package nl.jknaapen.fladder.updates

import android.app.Activity
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.*
import org.junit.Test

class UpdatePolicyTest {
    private val digest = "a".repeat(64)
    @Test fun installerCallbacksDistinguishReturnedFailuresFromUnconfirmedSuccess() {
        fun outcome(activityCode: Int, legacyStatus: Int = 0): String? {
            var outcome: String? = null
            completeInstallerResult(activityCode, legacyStatus, object : MethodChannel.Result {
                override fun success(result: Any?) { outcome = result as String }
                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) { outcome = errorCode }
                override fun notImplemented() = fail("unexpected installer callback")
            })
            return outcome
        }
        for ((legacy, reason) in mapOf(-4 to "space", -7 to "signature", -12 to "incompatible",
                -16 to "incompatible", -113 to "incompatible", -25 to "incompatible", -999 to "systemBlocked")) {
            assertEquals(reason, outcome(Activity.RESULT_FIRST_USER, legacy))
        }
        assertEquals("systemBlocked", outcome(Activity.RESULT_FIRST_USER))
        assertEquals("installCancelled", outcome(Activity.RESULT_CANCELED))
        assertEquals("installPending", outcome(Activity.RESULT_OK, 1))
        assertEquals("installPending", outcome(42))
    }
    @Test fun televisionUpdateMatchesBothPackagedAbisAndTheInstalledDistribution() {
        val tv = AndroidUpdatePlatform.TV
        val handset = AndroidUpdatePlatform.HANDSET
        assertEquals(tv, AndroidUpdatePlatform.fromMarker("android-tv"))
        assertEquals(handset, AndroidUpdatePlatform.fromMarker(null))
        assertNull(AndroidUpdatePlatform.fromMarker("foreign"))
        val arms = setOf("arm64-v8a", "armeabi-v7a")
        fun compatible(device: Set<String>, candidate: AndroidUpdatePlatform? = tv,
                       packaged: Set<String> = arms, installedCode: Long = 1077) =
            UpdatePolicy.compatible("com.jim608.jms", "com.jim608.jms", 100078, installedCode, 100078, "v", "v",
                24, 24, 34, packaged, device, tv, candidate)
        for (abi in arms) assertTrue(compatible(setOf(abi)))
        assertFalse(compatible(setOf("x86_64")))
        assertFalse(compatible(arms, candidate = handset))
        assertFalse(compatible(arms, candidate = null))
        assertFalse(compatible(arms, packaged = setOf("arm64-v8a")))
        assertFalse(compatible(arms, packaged = arms + "x86_64"))
        assertFalse(compatible(arms, installedCode = 100079))
        assertFalse(tv.acceptsAbis(listOf("armeabi-v7a", "armeabi-v7a"), arms))
        assertTrue(tv.hasRuntimeLibraries { true })
        assertFalse(tv.hasRuntimeLibraries { it != "lib/armeabi-v7a/libmpv.so" })
        assertFalse(tv.hasRuntimeLibraries { it != "lib/arm64-v8a/libapp.so" })
    }
    @Test fun tvTransfersAreBoundToTheirDedicatedFeedAndUniversalFile() {
        val repo = AndroidUpdatePlatform.TV_REPOSITORY
        val version = "0.12.1-jms.66"
        val apk = "JMS-Android-TV-${version}-universal.apk"
        fun key(source: String = repo, name: String = apk, platform: AndroidUpdatePlatform = AndroidUpdatePlatform.TV) =
            UpdatePolicy.transferBinding(source, "https://github.com/$source/releases/download/v$version/$name", version,
                100078, 24, "b".repeat(40), 100, digest, platform)
        assertNotNull(key())
        assertNull(key("jim608/JMS-Android"))
        assertNull(key(name = "JMS.apk"))
        assertNull(key(platform = AndroidUpdatePlatform.HANDSET))
    }
    @Test fun partialIsBoundToSourceContentAndExactTask() {
        fun binding(size: Long = 100, hash: String = digest, code: Long = 2006, source: String = "b".repeat(40),
                    repository: String = "test/jms", address: String = "https://github.com/test/jms/releases/download/v6/JMS.apk") =
            UpdatePolicy.transferBinding(repository, address, "v6", code, 24, source, size, hash)
        val original = binding()!!
        assertEquals(original, binding())
        assertNotEquals(original, binding(size = 101))
        assertNotEquals(original, binding(hash = "c".repeat(64)))
        assertNotEquals(original, binding(code = 2007))
        assertNotEquals(original, binding(source = "c".repeat(40)))
        assertNull(binding(address = "https://evil.test/JMS.apk"))
        assertNull(binding(repository = "other/jms"))
        val id = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
        assertEquals(UpdatePolicy.partialBinding(original, id), UpdatePolicy.partialBinding(original, id))
        assertNotEquals(UpdatePolicy.partialBinding(original, id),
            UpdatePolicy.partialBinding(original, "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"))
        assertNull(UpdatePolicy.partialBinding(original, "../fixture"))
    }
    @Test fun resumedHttpRequiresExactRangeOrFullRestart() {
        assertEquals(40L, UpdatePolicy.responseStart(206, "bytes 40-99/100", 40, 100))
        assertEquals(0L, UpdatePolicy.responseStart(200, null, 40, 100))
        assertEquals(0L, UpdatePolicy.responseStart(200, null, 0, 100))
        for (range in listOf("bytes 0-99/100", "bytes 40-98/100", "bytes 40-99/101", "bytes 40-99/*", null))
            assertNull(UpdatePolicy.responseStart(206, range, 40, 100))
        assertNull(UpdatePolicy.responseStart(206, "bytes 0-99/100", 0, 100))
        assertNull(UpdatePolicy.responseStart(416, null, 40, 100))
        assertNull(UpdatePolicy.responseStart(200, null, 101, 100))
    }
    @Test fun onlyOfficialHttpsAssets() {
        assertTrue(UpdatePolicy.assetAllowed("https://github.com/test/jms/releases/download/v6/JMS.apk", "test/jms"))
        for (url in listOf("http://github.com/test/jms/releases/download/v6/JMS.apk",
            "https://evil.test/test/jms/releases/download/v6/JMS.apk",
            "https://github.com/other/jms/releases/download/v6/JMS.apk"))
            assertFalse(UpdatePolicy.assetAllowed(url, "test/jms"))
        assertFalse(UpdatePolicy.assetAllowed("https://github.com/DonutWare/Fladder/releases/download/v6/Fladder.apk", "DonutWare/Fladder"))
        assertTrue(UpdatePolicy.redirectAllowed("https://release-assets.githubusercontent.com/path?signature=fixture"))
        assertFalse(UpdatePolicy.redirectAllowed("http://release-assets.githubusercontent.com/path"))
        assertFalse(UpdatePolicy.redirectAllowed("https://release-assets.githubusercontent.com.evil.test/path"))
    }
    @Test fun signerMustMatchInstalledNotRemoteJson() {
        assertTrue(UpdatePolicy.matchingSigners(setOf("local"), setOf("local")))
        assertFalse(UpdatePolicy.matchingSigners(setOf("local"), setOf("remote")))
        assertFalse(UpdatePolicy.matchingSigners(emptySet(), emptySet()))
    }
    @Test fun hashAndSizeBothRequired() {
        assertTrue(UpdatePolicy.matchingContent(10, 10, digest, digest))
        assertFalse(UpdatePolicy.matchingContent(10, 10, "b".repeat(64), digest))
        assertFalse(UpdatePolicy.matchingContent(9, 10, digest, digest))
        assertFalse(UpdatePolicy.matchingContent(0, 0, digest, digest))
        assertFalse(UpdatePolicy.matchingContent(UpdatePolicy.MAX_BYTES + 1, UpdatePolicy.MAX_BYTES + 1, digest, digest))
    }
    @Test fun actualArchiveMustMatchMetadataAndDevice() {
        fun valid(packageId: String = "com.jim608.jms", code: Long = 2006, name: String = "v6",
                  sdk: Int = 24, abis: Set<String> = setOf("arm64-v8a")) =
            UpdatePolicy.compatible(packageId, "com.jim608.jms", code, 2005, 2006, name, "v6", sdk, 24, 35,
                abis, setOf("arm64-v8a"))
        assertTrue(valid())
        assertFalse(valid(packageId = "com.other"))
        assertFalse(valid(code = 2005))
        assertFalse(valid(code = 2004))
        assertFalse(valid(code = 2007))
        assertFalse(valid(name = "other"))
        assertFalse(valid(sdk = 36))
        assertFalse(valid(abis = setOf("x86_64")))
    }
}
