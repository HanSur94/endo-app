package com.endoapp.app.content

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * Release signing guard (issue #55).
 *
 * Every sideload APK must be signed with the SAME persistent key: Android refuses to install an update
 * whose certificate differs, and the health database is excluded from backup, so a forced uninstall
 * loses the user's data. These tests pin the three rules that keep that true:
 *
 *   1. the release workflow never generates a key and never carries a signing password in the file,
 *   2. the :app build script takes the keystore and its passwords from environment variables only,
 *   3. the release build type is minified (R8) and wired to that signing config.
 *
 * Both files are declared test inputs in `app/build.gradle.kts`, so an edit reruns this test.
 */
class ReleaseSigningConfigTest {

    private val repoRoot: File = File(
        checkNotNull(System.getProperty("endo.repoRoot")) { "endo.repoRoot is set by app/build.gradle.kts" },
    )
    private val workflow: String = File(repoRoot, ".github/workflows/release.yml").readText()
    private val buildScript: String = File(repoRoot, "android/app/build.gradle.kts").readText()

    /** The workflow with YAML comments removed, so explanatory text cannot trip or satisfy a rule. */
    private val workflowCode: String =
        workflow.lineSequence().filterNot { it.trimStart().startsWith("#") }.joinToString("\n")

    @Test
    fun releaseWorkflow_neverGeneratesASigningKey() {
        assertFalse(
            "release.yml must not create a keystore: a key generated per run gives every APK a new " +
                "certificate, and users cannot update (issue #55).",
            workflowCode.contains("genkeypair") || workflowCode.contains("-genkey"),
        )
    }

    @Test
    fun releaseWorkflow_takesTheKeyFromSecretsOnly() {
        for (secret in listOf(
            "ANDROID_KEYSTORE_BASE64",
            "ANDROID_KEYSTORE_PASSWORD",
            "ANDROID_KEY_ALIAS",
            "ANDROID_KEY_PASSWORD",
        )) {
            assertTrue(
                "release.yml must read \${{ secrets.$secret }}.",
                workflowCode.contains("secrets.$secret"),
            )
        }
        val literalPassword = Regex("""(?im)^\s*[A-Z_]*(PASS|PASSWORD)[A-Z_]*\s*:\s*(?![$][{][{])\S+""")
        assertFalse(
            "release.yml must not contain a literal signing password; use repository secrets.",
            literalPassword.containsMatchIn(workflowCode),
        )
    }

    @Test
    fun releaseWorkflow_runsTestsBeforePublishing_andPublishAloneMayWrite() {
        assertTrue(
            "The Android build job must wait for the test lanes.",
            Regex("""(?s)\n  android:.*?needs:\s*\[[^\]]*test-android[^\]]*test-ios""").containsMatchIn(workflowCode),
        )
        assertTrue(
            "The workflow default must be read-only; only the publish job gets contents: write.",
            Regex("""(?m)^permissions:\s*\n\s+contents:\s*read""").containsMatchIn(workflowCode),
        )
        assertTrue(
            "Exactly one `contents: write` (the publish job).",
            Regex("""contents:\s*write""").findAll(workflowCode).count() == 1,
        )
    }

    @Test
    fun buildScript_signsFromEnvironmentVariables_andMinifiesRelease() {
        for (name in listOf(
            "OPENENDO_KEYSTORE_FILE",
            "OPENENDO_KEYSTORE_PASSWORD",
            "OPENENDO_KEY_ALIAS",
            "OPENENDO_KEY_PASSWORD",
        )) {
            assertTrue(
                "app/build.gradle.kts must read $name from the environment.",
                buildScript.contains("environmentVariable(\"$name\")"),
            )
        }
        assertFalse(
            "app/build.gradle.kts must not assign a literal store or key password.",
            Regex("""(storePassword|keyPassword)\s*=\s*"""").containsMatchIn(buildScript),
        )
        assertTrue(
            "The release build type must enable R8 (`isMinifyEnabled = true`).",
            Regex("""isMinifyEnabled\s*=\s*true""").containsMatchIn(buildScript),
        )
        assertTrue(
            "The release build type must use the `release` signing config when it exists.",
            buildScript.contains("signingConfigs.findByName(\"release\")"),
        )
    }
}
