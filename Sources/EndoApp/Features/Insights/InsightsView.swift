// Requirement: INST-01..04 / D-05 / D-07 / D-08 / D-12 / D-04 — the Insights dashboard (the Wave 4
// payoff screen).
//
// Cite UI-SPEC §"Component & Interaction Inventory" A/C: a grouped `List` inside a `NavigationStack`,
// navigation title "Insights", a11y id `insights.screen`. The reused `DisclaimerBanner` (renders
// `Disclaimer.text` verbatim) is PINNED at the top so the not-medical-advice framing is always visible
// with the insights (D-12), a11y id `insights.disclaimer`.
//
// SECTIONS (in order, UI-SPEC §A): Flare early-warning (`.flare`, placed FIRST — most time-sensitive, but
// CALMLY styled, D-07) → Trends (`.trend`) → Cycle phase (`.cyclePhase`) → Possible associations
// (`.correlation`) → Recommendations (`.recommendation`, after the associations they derive from — D-06).
// A section with ZERO gated insights is OMITTED entirely — NOT an empty
// shell. So a suppressed/no-cycle user (the engine emits zero `.cyclePhase`) has NO cycle-phase section
// at all (D-07; mirrors `home.cycleSummary.suppressed`'s no-phantom posture). The E2E asserts this by
// the ABSENCE of `insights.section.cyclePhase`.
//
// THREE HONEST STATES (UI-SPEC §C):
//   • Empty   — zero gated insights → a single warm full-screen empty state (NOT empty sections),
//               a11y id `insights.empty`. No fake/placeholder cards.
//   • Sparse  — a per-signal "Not enough data yet." card (`insight.isInsufficiencyNotice`), rendered by
//               `InsightCardView` (a11y id `insights.card.<signalKey>.insufficient`).
//   • Suppressed — the cycle-phase section is provably absent (see above).
//
// INSTANT LOAD + RECOMPUTE (D-04 / SC2): on appear we call `coordinator.loadCached()` (the screen paints
// instantly from the fingerprint-keyed cache) then `coordinator.dataChanged()` (kick a debounced off-main
// recompute). While `coordinator.isUpdating`, a small NON-BLOCKING "Updating…" caption shows (a11y id
// `insights.updating`) — NEVER a full-screen blocking spinner; cached content stays visible.
//
// DISMISS (D-09/D-10): each card's `onDismiss` builds a `SwiftDataRepository(context: modelContext)` (mirror
// `HomeView`'s seam), calls `dismissInsight(signalKey:)` (persists a Phase-6 `DismissedInsight`, syncs via
// Phase 4, stays gone), then `coordinator.dataChanged()` so the recompute EXCLUDES it.
//
// FOREGROUND (D-01): `@Environment(\.scenePhase)` → on `.active` we call `coordinator.dataChanged()` so a
// return-to-foreground refreshes the insights without a full reload.
//
// MV pattern (D-12): the view observes the injected `@Observable InsightsCoordinator`; no ViewModel.
import SwiftUI
import EndoInsights

struct InsightsView: View {
    @Environment(\.scenePhase) private var scenePhase
    /// The integration brain (08-02): `insights` + `isUpdating`, driven by `loadCached()`/`dataChanged()`.
    @Environment(\.insightsCoordinator) private var coordinator

    /// The cross-tab scatter deep-link router (SCAT-04). The `.correlation` card affordance sets its
    /// `pendingScatter` payload; the consented-branch `ExploreView` consumes it. Observed ONLY here in the
    /// consented shell (consent-by-construction). Wired into the card in Task 2.
    @Environment(\.exploreScatterRouter) private var scatterRouter

    /// The consented shell's active-tab binding (SCAT-04). The `.correlation` card affordance selects
    /// `.explore` through this after setting the router payload, so the deep-link switches to the scatter.
    /// A default `.constant(.insights)` keeps previews/tests that omit it compiling.
    var selectedTab: Binding<ConsentedTab> = .constant(.insights)

    /// The per-view repository seam (mirrors `ExploreView`/`HomeView`'s construction) for the ONE
    /// suppression read that gates the scatter deep-link affordance (SCAT-04).
    @Environment(\.modelContext) private var modelContext

    /// The bleeding-suppression flag driving the `.correlation` card's scatter-deep-link gate (SCAT-04) —
    /// the latest snapshot's `suppressed` (defaults to `false` when there is no data, matching the accessor
    /// posture). A `(try? …) ?? false` per-view read mirroring `ExploreView.suppressed`; a read failure
    /// degrades to "not suppressed" (the resolver still HIDES a bleeding axis only when suppressed, so a
    /// failure can never EXPOSE a bleeding axis it should hide — it just keeps the normal gate).
    ///
    /// Read once per appearance from the treatment state (issue #39). It used to be computed in `body`
    /// by loading every day of history, for this one flag.
    @State private var suppressed = false

    // MARK: - Screen order state (issue #45)

    /// Categories the user opened with "Show all". Ephemeral: a fresh visit starts folded again.
    @State private var expandedKinds: Set<InsightKind> = []
    /// The full not-medical-advice text is shown on the first visit; afterwards one line that opens it.
    @AppStorage("insights.disclaimerSeen") private var disclaimerSeen = false
    @State private var showingFullDisclaimer = false
    /// The finding keys that were on screen at the last visit (one per line); `nil` before the first.
    @AppStorage("insights.seenSignalKeys") private var seenKeysStored: String?
    /// The "new" marks of THIS visit, fixed on appear so they do not vanish while the user is reading.
    @State private var newKeys: Set<String> = []
    /// The width of the screen's content area. Wide enough (an iPad at regular width): the cards of a
    /// category are laid out in two columns (issue #49). An iPhone stays below the limit.
    @State private var contentWidth: CGFloat = 0
    private var columns: Int { BloomLayout.columns(forContentWidth: contentWidth) }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            List {
                // Serif header + honest subtitle (presentational chrome). The subtitle reuses neutral,
                // ClaimsPolicy-clean vocabulary ("patterns in your own data") — no forbidden verb,
                // gendered token, imperative, or alarmist term.
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Insights").bloomTitle()
                        Text("Patterns in your own data, as they build over time.")
                            .font(.subheadline)
                            .foregroundStyle(Color.inkSecondary)
                    }
                    .listRowBackground(Color.clear)
                }

                // Not-medical-advice framing (D-12) — always on screen with the insights. The full text
                // on the first visit; afterwards one line that opens the full text (issue #45).
                Section {
                    if !disclaimerSeen || showingFullDisclaimer {
                        DisclaimerBanner()
                            .accessibilityIdentifier("insights.disclaimer")
                    } else {
                        Button {
                            showingFullDisclaimer = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "info.circle").accessibilityHidden(true)
                                Text(InsightsCopy.disclaimerShort).font(.footnote.weight(.semibold))
                                Spacer(minLength: 8)
                                Text(InsightsCopy.disclaimerReadFull).font(.footnote)
                                Image(systemName: "chevron.down").font(.caption2).accessibilityHidden(true)
                            }
                            .foregroundStyle(Color.plum)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("insights.disclaimer")
                    }
                }

                if coordinator.insights.isEmpty {
                    // Warm empty state (NOT empty sections) — nothing gated yet.
                    emptyState
                } else {
                    highlightsSection(proxy: proxy)
                    // The kind-sections, in order. Each is omitted entirely when it has zero
                    // insights (so suppressed → NO cycle-phase section — D-07).
                    // Flare early-warning is placed FIRST (D-07 / UI-SPEC §A): the most time-sensitive
                    // section sits at the top so it is the most discoverable — BUT it is rendered with the
                    // IDENTICAL calm `section(...)` helper + reused InsightCardView (NO alarm color, NO
                    // badge, NO exclamation): time-sensitivity is conveyed by POSITION only, never by
                    // alarm visuals (the "warning that must not alarm" contract). Omit-when-empty is
                    // inherited from the helper, so a suppressed/sparse/insufficient user has NO flare
                    // section at all (absence-by-omission honesty — proven by the E2E + the package gate).
                    section(
                        title: FlareCopy.sectionFlare,
                        identifier: "insights.section.flare",
                        kind: .flare)
                    section(
                        title: InsightsCopy.sectionTrends,
                        identifier: "insights.section.trends",
                        kind: .trend)
                    section(
                        title: InsightsCopy.sectionCyclePhase,
                        identifier: "insights.section.cyclePhase",
                        kind: .cyclePhase)
                    section(
                        title: InsightsCopy.sectionCorrelations,
                        identifier: "insights.section.correlations",
                        kind: .correlation)
                    // Recommendations read AFTER the associations they derive from (D-06). Omit-when-empty
                    // is inherited from the helper, so a suppressed/sparse user has NO recommendations
                    // section (D-06/D-08/SC3). Reuses the kind-agnostic InsightCardView + dismiss path.
                    section(
                        title: RecommendationsCopy.sectionRecommendations,
                        identifier: "insights.section.recommendations",
                        kind: .recommendation)
                    pendingSection
                }
            }
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvas)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { contentWidth = $0 }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("insights.screen")
            .toolbar {
                // Non-blocking recompute affordance (SC2): a subtle "Updating…" caption, NEVER a
                // full-screen blocking spinner. Cached content stays on screen during a recompute.
                ToolbarItem(placement: .topBarTrailing) {
                    if coordinator.isUpdating {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text(InsightsCopy.updating)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityIdentifier("insights.updating")
                    }
                }
            }
        }
        .onAppear {
            // Instant cache load (D-04), then kick a debounced off-main recompute (08-02).
            coordinator.loadCached()
            coordinator.dataChanged()
            suppressed = (try? SwiftDataRepository(context: modelContext).isSuppressed()) ?? false
            newKeys = InsightsLayout.newKeys(coordinator.insights, seen: InsightsLayout.decodeSeen(seenKeysStored))
        }
        // A visit ends when the user switches to another tab or leaves the app while on this one. Tied
        // to those two events, not to `onDisappear`, which a `TabView` can fire without a real visit.
        .onChange(of: selectedTab.wrappedValue) { old, new in
            if old == .insights && new != .insights { endVisit() }
        }
        // Foreground recompute (D-01): a return-to-active refreshes the insights non-blockingly.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                coordinator.dataChanged()
            } else if phase == .background && selectedTab.wrappedValue == .insights {
                endVisit()
            }
        }
    }

    // MARK: - Section (omitted when it has zero insights — D-07)

    /// A grouped `Section` of insight cards for ONE kind, or `EmptyView` when that kind has no gated
    /// insights (so the section never renders as an empty shell — the suppressed cycle-phase case).
    @ViewBuilder
    private func section(title: String, identifier: String, kind: InsightKind) -> some View {
        // Strongest first; a long category shows its first few and folds the rest (issue #45). The
        // "not enough data yet" notices are gathered into one progress card at the end instead.
        let ranked = InsightsLayout.ranked(coordinator.insights, kind: kind)
        let kindInsights = InsightsLayout.visible(ranked, expanded: expandedKinds.contains(kind))
        if !kindInsights.isEmpty {
            // Read the suppression flag ONCE per section render (not per card) — the same value gates every
            // card's scatter affordance (SCAT-04).
            let isSuppressed = suppressed
            Section(title) {
                if columns > 1 {
                    // Wide screen: the cards side by side, in reading order. A row is keyed by its first
                    // card, which is where "Strongest patterns" jumps to (`rowID`). In a row the swipe
                    // is not available; the card's menu (touch and hold) and its VoiceOver action
                    // remove a card as before.
                    // The only card of a category gets a readable width instead of half an empty row.
                    let perRow = min(columns, kindInsights.count)
                    ForEach(BloomLayout.rows(kindInsights, columns: perRow), id: \.[0].id) { row in
                        HStack(alignment: .top, spacing: 16) {
                            ForEach(row) { insight in card(insight, suppressed: isSuppressed) }
                            if row.count < perRow {
                                Color.clear.frame(maxWidth: .infinity).accessibilityHidden(true)
                            }
                        }
                        .frame(maxWidth: perRow == 1 ? BloomLayout.loneCardMaxWidth : nil)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // In line with the other rows, whose background reaches to the section's edge.
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                } else {
                    ForEach(kindInsights) { insight in card(insight, suppressed: isSuppressed) }
                }
                if ranked.count > InsightsLayout.visible(ranked, expanded: false).count {
                    let isExpanded = expandedKinds.contains(kind)
                    Button(isExpanded ? InsightsCopy.showFewer : InsightsCopy.showAll(ranked.count)) {
                        if isExpanded { expandedKinds.remove(kind) } else { expandedKinds.insert(kind) }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.plum)
                    .accessibilityIdentifier("\(identifier).showAll")
                    // Beside free-standing cards a white row would have only its lower corners rounded.
                    .listRowBackground(columns > 1 ? Color.clear : nil)
                }
            }
            .accessibilityIdentifier(identifier)
        }
    }

    private func card(_ insight: Insight, suppressed isSuppressed: Bool) -> some View {
        InsightCardView(
            insight: insight,
            onDismiss: { dismiss(insight) },
            suppressed: isSuppressed,
            onOpenScatter: { pending in
                // SCAT-04: carry the resolver's TYPED axes to the router, then switch to the
                // Explore tab so the consented-branch `ExploreView` consumes the payload (prefill
                // + mode=.scatter). Order: set payload BEFORE selecting the tab so the value is
                // present the moment ExploreView observes the router on appear/onChange.
                scatterRouter.pendingScatter = pending
                selectedTab.wrappedValue = .explore
            }
        )
    }

    /// The id of the list row that shows `insight`: the card itself in one column, the first card of
    /// its row in two.
    private func rowID(of insight: Insight) -> Insight.ID {
        guard columns > 1 else { return insight.id }
        let ranked = InsightsLayout.ranked(coordinator.insights, kind: insight.kind)
        let visible = InsightsLayout.visible(ranked, expanded: expandedKinds.contains(insight.kind))
        guard let index = visible.firstIndex(where: { $0.id == insight.id }) else { return insight.id }
        return visible[index - index % columns].id
    }

    /// The visit is over: the full note has been shown once, and what was on screen now counts as seen.
    private func endVisit() {
        disclaimerSeen = true
        showingFullDisclaimer = false
        if !coordinator.insights.isEmpty {
            seenKeysStored = InsightsLayout.encodeSeen(coordinator.insights)
        }
        newKeys = []
    }

    // MARK: - Strongest patterns + progress card (issue #45)

    /// The few strongest findings by name, each a jump to its card below. Rows, not a second copy of
    /// the cards, so a finding is on screen once.
    @ViewBuilder
    private func highlightsSection(proxy: ScrollViewProxy) -> some View {
        let highlights = InsightsLayout.highlights(coordinator.insights)
        if highlights.count > 1 {
            Section(InsightsCopy.highlightsTitle) {
                // Keyed by signalKey, NOT by the insight id the cards below use: with the same id twice
                // in one list, the jump would land on the row that was just tapped.
                ForEach(highlights, id: \.signalKey) { insight in
                    Button {
                        withAnimation { proxy.scrollTo(rowID(of: insight), anchor: .top) }
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(insight.headline)
                                .font(.subheadline)
                                .foregroundStyle(Color.ink)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            if newKeys.contains(insight.signalKey) {
                                Text(InsightsCopy.newBadge)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Color.plum)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Color.petal, in: Capsule())
                            }
                            Image(systemName: "chevron.down")
                                .font(.caption2)
                                .foregroundStyle(Color.inkMuted)
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .accessibilityIdentifier("insights.section.highlights")
        }
    }

    /// One card for every pattern that still lacks data, instead of one card each.
    @ViewBuilder
    private var pendingSection: some View {
        let pending = InsightsLayout.pendingCount(coordinator.insights)
        if pending > 0 {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(InsightsCopy.pendingPatterns(pending))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ink)
                    Text(InsightsCopy.sparseSubtitle)
                        .font(.footnote)
                        .foregroundStyle(Color.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("insights.card.pending.insufficient")
            }
        }
    }

    // MARK: - Empty state (UI-SPEC §C — warm, full-screen, NOT empty sections)

    private var emptyState: some View {
        Section {
            VStack(spacing: 12) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(InsightsCopy.emptyHeading)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(InsightsCopy.emptyBody)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
            // One contained VoiceOver element reading the heading + body.
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("insights.empty")
        }
    }

    // MARK: - Dismiss (D-09/D-10 — persist + recompute-excludes)

    /// Hand the dismissal to the coordinator (D-09/D-10): it persists the Phase-6 `DismissedInsight`
    /// THROUGH ITS OWN context (syncs via Phase 4 — stays gone across sessions and devices) and triggers a
    /// recompute that EXCLUDES the signalKey. Routing the write through the coordinator (NOT the view's
    /// separate `modelContext`) guarantees the recompute's `dismissedSignalKeys()` read observes it — the
    /// card stays gone, not just until the next recompute re-adds it.
    private func dismiss(_ insight: Insight) {
        coordinator.dismiss(signalKey: insight.signalKey)
    }
}
