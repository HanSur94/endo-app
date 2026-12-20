// The registered user-facing copy for the Phase-23 encrypted export/import surface — a new
// `AuditableCopy` source in `:app`. Per the LOAD-BEARING RULE (CLAUDE.md / MEMORY
// `endo-copy-audit-substring-gate`), every string here is registered into [CopyAuditRegistry.sources]
// in the SAME change that introduces the export/import screen that renders it, so `CopyAuditTest` scans
// it from birth. An unregistered string silently escapes the substring scans — registration IS the
// enforcement.
//
// SUBSTRING-GATE DISCIPLINE (RESEARCH §"Copy discipline"): the CopyAudit scan is a case-insensitive
// SUBSTRING match against `ClaimsPolicy` (causal / imperative / alarmist / gendered / precision). Every
// candidate below was hand-verified against the forbidden lists — notably the gendered `her` trap
// (dodged: none of these carry `here`/`where`/`recovered`-style hosts of `her`), the imperative `use`
// trap, and the causal `cure`/`treat`/`will` traps. Nothing here reaches for a stack trace or an
// exception detail — the three error messages are the ONLY thing the user ever sees for a failed
// import, mapped via [messageForError].
package com.endoapp.app.content

import com.endoapp.app.R
import com.endoapp.app.export.ExportError

/**
 * The fixed export/import + passphrase + cannot-recover + progress + 3-gentle-error strings rendered by
 * the Phase-23 export/import surface. Exposed as named constants so each composable references a single
 * source, and collected in [auditableStrings] for the `CopyAudit` substring scan.
 *
 * The three ERROR strings ([NOT_AN_EXPORT], [WRONG_PASSPHRASE], [UNSUPPORTED]) map 1:1 to the
 * [ExportError] taxonomy via [messageForError] — each calm, distinct, and never a leaked exception. The
 * cannot-recover warning ([CANNOT_RECOVER]) is present and honest: a lost passphrase means a file that
 * cannot be opened, stated plainly.
 */
object ExportImportCopy : AuditableCopy {

    // --- Section + entry labels ---

    /** Section header for the export/import controls in Settings. */
    val SECTION_HEADER: String get() = str(R.string.export_section_header)

    /** Export entry label — opens the passphrase + destination flow. */
    val EXPORT_LABEL: String get() = str(R.string.export_export_label)

    /** Import entry label — opens the file + passphrase flow. */
    val IMPORT_LABEL: String get() = str(R.string.export_import_label)

    // --- Passphrase UX ---

    /** Choose-passphrase field label (export). */
    val CHOOSE_PASSPHRASE: String get() = str(R.string.export_choose_passphrase)

    /** Confirm-passphrase field label (export). */
    val CONFIRM_PASSPHRASE: String get() = str(R.string.export_confirm_passphrase)

    /** Passphrase field label (import) — the existing passphrase that opens the picked file. */
    val ENTER_PASSPHRASE: String get() = str(R.string.export_enter_passphrase)

    /** Shown when the choose + confirm passphrase fields disagree. */
    val PASSPHRASE_MISMATCH: String get() = str(R.string.export_passphrase_mismatch)

    /**
     * The honest cannot-be-recovered warning (RESEARCH §"Copy discipline": clear + honest). A lost
     * passphrase means an unopenable file — there is no recovery path, so the copy says so plainly.
     */
    val CANNOT_RECOVER: String get() = str(R.string.export_cannot_recover)

    // --- In-progress (indeterminate spinner) ---

    /** Export-in-progress spinner label (the off-main KDF is running). */
    val EXPORT_IN_PROGRESS: String get() = str(R.string.export_export_in_progress)

    /** Import-in-progress spinner label (the off-main KDF is running). */
    val IMPORT_IN_PROGRESS: String get() = str(R.string.export_import_in_progress)

    // --- Success ---

    /** Export success (read-back verified). */
    val EXPORT_SUCCESS: String get() = str(R.string.export_export_success)

    /** Import success (envelope upserted). */
    val IMPORT_SUCCESS: String get() = str(R.string.export_import_success)

    // --- Failure: read-back verify (export) ---

    /**
     * Read-back-verify failure (export). The write "succeeded" but the bytes that landed did not decode
     * back — the honest "not saved" message, never a premature success (threat T-23-07).
     */
    val READ_BACK_FAILED: String get() = str(R.string.export_read_back_failed)

    // --- Failure: the three gentle import error messages (map 1:1 to ExportError) ---

    /** [ExportError.NotAnExport] — wrong magic / truncated frame / unparseable header. */
    val NOT_AN_EXPORT: String get() = str(R.string.export_not_an_export)

    /** [ExportError.WrongPassphrase] — the GCM tag did not verify (calm, no blame). */
    val WRONG_PASSPHRASE: String get() = str(R.string.export_wrong_passphrase)

    /** [ExportError.Unsupported] — a newer container / header / schema version. */
    val UNSUPPORTED: String get() = str(R.string.export_unsupported)

    override val auditableStrings: List<String> get() = listOf(
        SECTION_HEADER,
        EXPORT_LABEL,
        IMPORT_LABEL,
        CHOOSE_PASSPHRASE,
        CONFIRM_PASSPHRASE,
        ENTER_PASSPHRASE,
        PASSPHRASE_MISMATCH,
        CANNOT_RECOVER,
        EXPORT_IN_PROGRESS,
        IMPORT_IN_PROGRESS,
        EXPORT_SUCCESS,
        IMPORT_SUCCESS,
        READ_BACK_FAILED,
        NOT_AN_EXPORT,
        WRONG_PASSPHRASE,
        UNSUPPORTED,
    )
}

/**
 * The pure taxonomy → message mapper (threat T-23-05). Maps each [ExportError] to exactly ONE registered
 * [ExportImportCopy] string. The ViewModel calls THIS for an import failure — it never surfaces an
 * exception, class name, or file byte. Total over the sealed [ExportError] (the `when` is exhaustive).
 */
fun messageForError(error: ExportError): String = when (error) {
    ExportError.NotAnExport -> ExportImportCopy.NOT_AN_EXPORT
    ExportError.WrongPassphrase -> ExportImportCopy.WRONG_PASSPHRASE
    ExportError.Unsupported -> ExportImportCopy.UNSUPPORTED
}
