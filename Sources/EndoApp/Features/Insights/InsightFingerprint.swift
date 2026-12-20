// Requirement: D-04 / INST-02 — the pure, launch-stable input fingerprint that drives the
// `InsightsCoordinator`'s cache hit/miss decision.
//
// The coordinator recomputes insights only when its INPUTS change. The inputs are: what is logged on
// every day, the day the insights are computed for, the dismissed set and the language. The fingerprint
// is a digest of all of them (issue #38): it used to be the number of days and the latest day only, so
// changing a severity, adding a symptom to an existing day, a Health import on an existing day or the
// date rolling over left it unchanged and the insights stale until the next launch.
//
// It MUST NOT use `Set.hashValue` / `Array.hashValue` — Swift seeds `Hashable` with per-process
// randomness, so such a fingerprint would differ on every launch and force a recompute on every cold
// start (defeating the instant cached load, D-04). SHA-256 over a canonical text is the same on every
// launch of the same build; a new build may describe a snapshot differently, which costs one recompute.
//
// PURITY: no I/O, no store access, no logging (T-08-05) — a value-in / string-out function.
import Foundation
import CryptoKit
import EndoInsights

/// The pure, launch-stable input fingerprint (D-04). `make` is a deterministic function of
/// `(snapshots, dismissed)` only — identical inputs always yield the identical string, across calls and
/// across launches.
enum InsightFingerprint {

    /// Build the fingerprint from the coordinator's inputs.
    ///
    /// Components: `count | content digest | as-of day | dismissed [| language]`
    ///   - the number of day snapshots,
    ///   - a SHA-256 digest of every snapshot's full content, in day order, so ANY edit flips it,
    ///   - the day the insights are computed for (the windows "last 7 days" move with it),
    ///   - the dismissed signalKeys, sorted, so set order never matters,
    ///   - a digest of the no-cycle periods and medication names, when a context is passed,
    ///   - a language other than English (English adds nothing, as before).
    static func make(
        snapshots: [DaySnapshot],
        dismissed: Set<String>,
        asOf: Date? = nil,
        context: InsightsContext? = nil,
        calendar: Calendar = .current,
        language: InsightLanguage = .current
    ) -> String {
        var hasher = SHA256()
        for snapshot in snapshots.sorted(by: { $0.day < $1.day }) {
            hasher.update(data: Data(canonical(snapshot).utf8))
            hasher.update(data: Data([0x1e]))
        }
        let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        let asOfDay = asOf.map { String(Int(calendar.startOfDay(for: $0).timeIntervalSince1970)) } ?? "-"
        let dismissedCanonical = dismissed.sorted().joined(separator: ",")
        var base = "\(snapshots.count)|\(digest)|\(asOfDay)|\(dismissedCanonical)"
        if let context { base += "|" + contextDigest(context) }
        return language == .en ? base : "\(base)|\(language.rawValue)"
    }

    /// A digest of the engine's extra inputs (issues #28, #30): moving, ending or removing a no-cycle
    /// period, or renaming a medication, has to recompute even when no day changed. Only a hash is
    /// kept, so no medication name ends up in the stored fingerprint.
    static func contextDigest(_ context: InsightsContext) -> String {
        var hasher = SHA256()
        if let periods = context.suppression {
            hasher.update(data: Data("periods:".utf8))
            for period in periods.sorted(by: { $0.start < $1.start }) {
                let end = period.end.map { String(Int($0.timeIntervalSince1970)) } ?? "open"
                hasher.update(data: Data("\(Int(period.start.timeIntervalSince1970))-\(end);".utf8))
            }
        } else {
            hasher.update(data: Data("periods:flags;".utf8))
        }
        for (id, name) in context.medicationNames.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            hasher.update(data: Data("\(id.uuidString)=\(name)\u{1e}".utf8))
        }
        return hasher.finalize().prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// Every stored field of the snapshot with its value, by name (a `nil` stays distinct from a 0), so
    /// a field added to `DaySnapshot` later is covered without touching this file. The rows of one day
    /// come back from the store in no fixed order, so the elements of a list are sorted: the same day
    /// read twice gives the same text.
    static func canonical(_ snapshot: DaySnapshot) -> String {
        Mirror(reflecting: snapshot).children.map { child in
            let name = child.label ?? "?"
            if let list = child.value as? [Any] {
                return "\(name)=[\(list.map { String(reflecting: $0) }.sorted().joined(separator: ","))]"
            }
            return "\(name)=\(String(reflecting: child.value))"
        }.joined(separator: ";")
    }
}
