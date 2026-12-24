// EndoInsights — CorrelationStats: the pure statistical math the correlation engine stands on
// (Phase 7, Plan 01 / D-01/D-02/D-05/D-07/D-08/D-16/D-18 / SC1 / V7).
//
// THE NEW IP (D-18). A package-internal `enum` of pure, deterministic, Foundation-only helpers — each
// independently unit-tested against HAND-COMPUTED known values (CorrelationStatsTests) BEFORE any insight
// is built on it. Mirrors `TrendsEngine`'s "each helper independently testable" discipline and its
// `guard !values.isEmpty else { return nil }` never-coerce-empty-to-0 honesty invariant.
//
// Determinism (D-16): every function is pure `Double`/`Int` arithmetic over its arguments — NO `Date.now`,
// NO `UUID()`, NO RNG, NO dictionary-iteration-order dependence (the BH sort is keyed by value then index).
// Foundation-only (SC1): the BoundaryLint scans this file; it imports ONLY Foundation. No logging of any
// severity/factor value (V7 / T-07-02) — pure value-in, value-out.
import Foundation

enum CorrelationStats {

    // LOAD-BEARING (07-RESEARCH.md lines 199–207): a bare `lgamma(5.0)` is AMBIGUOUS in Swift 6 — two
    // overloads exist ((Double)->Double and the lgamma_r-style (Double)->(Double,Int)) and it will NOT
    // compile ("ambiguous use of 'lgamma'"). Bind the scalar overload ONCE here and use it everywhere.
    //   lgammaScalar(5.0) ≈ 3.17805383  == ln(24) == ln(4!)   ✓  (verified)
    // A computed property (not `static let`) so Swift 6 strict concurrency doesn't flag a non-Sendable
    // function-typed stored static; the bind is the load-bearing part, not the storage.
    private static var lgammaScalar: (Double) -> Double { (lgamma as (Double) -> Double) }

    // MARK: - One rank-based pass per pair (GitHub issue #29).

    /// Everything the severity arm needs from two groups, from ONE sort of the pooled values instead of
    /// two separate O(m·n) pair scans: the Mann–Whitney `U` of the present group, the tie term
    /// Σ(t³ − t), and from them Cliff's δ and the tie-corrected normal p.
    ///
    /// The numbers are the same as the pair scans gave, to the last bit: with mid-ranks,
    /// `U = R_W − m(m+1)/2 = #{w>o} + ½·#{w==o}` (every term is a multiple of ½, exact in a `Double`), and
    /// `#{w>o} − #{w<o} = 2U − m·n`. `CorrelationStatsTests` compares both against the pair scans.
    struct RankSummary: Equatable {
        let m: Int
        let n: Int
        /// `#{w>o} + ½·#{w==o}` over all (present, absent) pairs.
        let u: Double
        /// Σ(t³ − t) over the groups of equal pooled values.
        let tieSum: Double

        /// Cliff's δ = (#{w>o} − #{w<o}) / (m·n).
        var cliffsDelta: Double { (2 * u - Double(m * n)) / Double(m * n) }
        /// Mean of `U` when the group labels are exchangeable.
        var meanU: Double { Double(m * n) / 2.0 }
        /// Tie-corrected variance of `U`: (m·n/12)·((N+1) − Σ(t³−t)/(N(N−1))).
        var varianceU: Double {
            let total = Double(m + n)
            let tieTerm = total > 1 ? tieSum / (total * (total - 1)) : 0.0
            return (Double(m * n) / 12.0) * ((total + 1) - tieTerm)
        }
    }

    /// `nil` when either group is empty (never coerced to 0).
    static func rankSummary(present W: [Double], absent O: [Double]) -> RankSummary? {
        let m = W.count, n = O.count
        guard m > 0, n > 0 else { return nil }
        // Pooled values with their group, sorted by value. Group order inside a tie does not matter:
        // every member of a tie gets the same mid-rank.
        var pooled: [(value: Double, isPresent: Bool)] = []
        pooled.reserveCapacity(m + n)
        for w in W { pooled.append((w, true)) }
        for o in O { pooled.append((o, false)) }
        pooled.sort { $0.value < $1.value }

        var rankSumPresent = 0.0
        var tieSum = 0.0
        var i = 0
        while i < pooled.count {
            var j = i + 1
            var presentInTie = pooled[i].isPresent ? 1 : 0
            while j < pooled.count, pooled[j].value == pooled[i].value {
                if pooled[j].isPresent { presentInTie += 1 }
                j += 1
            }
            let t = Double(j - i)
            // Ranks i+1 ... j share the mid-rank (i + 1 + j) / 2.
            let midRank = Double(i + 1 + j) / 2.0
            rankSumPresent += midRank * Double(presentInTie)
            tieSum += t * t * t - t
            i = j
        }
        let u = rankSumPresent - Double(m) * Double(m + 1) / 2.0
        return RankSummary(m: m, n: n, u: u, tieSum: tieSum)
    }

    // MARK: - Cliff's delta — (#{w>o} − #{w<o}) / (m·n), range [-1,+1], ties contribute 0 (D-01).

    /// Cliff's delta over factor-present severities `W` and factor-absent severities `O`.
    /// nil on either empty group (never coerce to 0).
    static func cliffsDelta(present W: [Double], absent O: [Double]) -> Double? {
        rankSummary(present: W, absent: O)?.cliffsDelta
    }

    // MARK: - Mean difference — mean(W) − mean(O); nil on either empty (D-07 headline).

    static func meanDifference(present W: [Double], absent O: [Double]) -> Double? {
        guard !W.isEmpty, !O.isEmpty else { return nil }
        let meanW = W.reduce(0, +) / Double(W.count)
        let meanO = O.reduce(0, +) / Double(O.count)
        return meanW - meanO
    }

    // MARK: - Risk difference / risk ratio over a 2×2 (D-02). An empty arm is UNOBSERVED, never 0 (Pitfall 2).

    /// P(symptom|factor) − P(symptom|no factor). nil when either arm (a+b or c+d) is unobserved.
    static func riskDifference(a: Int, b: Int, c: Int, d: Int) -> Double? {
        guard a + b > 0, c + d > 0 else { return nil }
        return Double(a) / Double(a + b) - Double(c) / Double(c + d)
    }

    /// [P(symptom|factor)] / [P(symptom|no factor)] — the "lift". nil when the reference rate is 0.
    static func riskRatio(a: Int, b: Int, c: Int, d: Int) -> Double? {
        guard a + b > 0, c + d > 0 else { return nil }
        let reference = Double(c) / Double(c + d)
        guard reference > 0 else { return nil }
        return (Double(a) / Double(a + b)) / reference
    }

    // MARK: - Fisher's exact two-tailed (2×2). Hypergeometric sum via log-factorials (no overflow).

    /// log C(n, k) via the bound scalar lgamma overload.
    private static func lnChoose(_ n: Int, _ k: Int) -> Double {
        guard k >= 0, k <= n else { return -Double.infinity }
        return lgammaScalar(Double(n) + 1) - lgammaScalar(Double(k) + 1) - lgammaScalar(Double(n - k) + 1)
    }

    /// P(table) under the hypergeometric null: C(a+b,a)·C(c+d,c) / C(n, a+c).
    private static func hypergeometricProbability(a: Int, b: Int, c: Int, d: Int) -> Double {
        let n = a + b + c + d
        let lnP = lnChoose(a + b, a) + lnChoose(c + d, c) - lnChoose(n, a + c)
        return exp(lnP)
    }

    /// Two-tailed p = Σ P(table') over all margin-preserving tables whose probability ≤ P(observed).
    /// Iterates the upper-left cell `a` over its feasible range given fixed margins.
    static func fisherExactTwoTailed(a: Int, b: Int, c: Int, d: Int) -> Double {
        let r1 = a + b          // row 1 total
        let r2 = c + d          // row 2 total
        let c1 = a + c          // col 1 total
        guard r1 >= 0, r2 >= 0, c1 >= 0 else { return 1.0 }

        let observed = hypergeometricProbability(a: a, b: b, c: c, d: d)
        // a ranges over max(0, c1 − r2) ... min(r1, c1) so all four cells stay non-negative.
        let aMin = max(0, c1 - r2)
        let aMax = min(r1, c1)
        guard aMin <= aMax else { return 1.0 }

        var total = 0.0
        for ai in aMin...aMax {
            let bi = r1 - ai
            let ci = c1 - ai
            let di = r2 - ci
            let p = hypergeometricProbability(a: ai, b: bi, c: ci, d: di)
            // Tiny epsilon so the observed table's own probability (and equal-probability mirrors) are included.
            if p <= observed * (1 + 1e-7) { total += p }
        }
        return min(total, 1.0)
    }

    // MARK: - Standard-normal CDF — Φ(x) = 0.5·(1 + erf(x/√2)). `erf` is direct through Foundation.

    static func normalCDF(_ x: Double) -> Double {
        0.5 * (1 + erf(x / 2.0.squareRoot()))
    }

    // MARK: - Mann–Whitney U normal-approx p (tie-corrected σ_U, NO continuity correction). Uses the rank pass.

    /// U = #{w>o} + 0.5·#{w==o}; z = (U − μ_U)/σ_U with tie-corrected σ_U; p = 2·(1 − Φ(|z|)).
    /// Degenerate σ_U (e.g. all-tied pooled values) → defined sentinel p = 1.0.
    ///
    /// NO CONTINUITY CORRECTION (WR-03): the numerator is `U − μ_U` with no `±0.5` term. This matches
    /// `scipy.stats.mannwhitneyu(method='asymptotic', use_continuity=False)` EXACTLY (validated to machine
    /// epsilon). The no-continuity form gives a slightly SMALLER p (slightly more permissive) than the
    /// continuity-corrected form — documented here explicitly so a maintainer does not "fix" a non-bug or
    /// assume a more conservative p than is actually produced. The downstream three-AND gate (effect floor
    /// AND n ≥ minSample AND BH-FDR) is the real suppression backstop, not a 0.5 continuity nudge here.
    static func mannWhitneyP(present W: [Double], absent O: [Double]) -> Double {
        guard let summary = rankSummary(present: W, absent: O) else { return 1.0 }
        return mannWhitneyP(summary)
    }

    /// The same p from an already computed rank pass (issue #29: one pass per pair).
    static func mannWhitneyP(_ summary: RankSummary) -> Double {
        let varianceU = summary.varianceU
        guard varianceU > 0 else { return 1.0 }
        let z = (summary.u - summary.meanU) / varianceU.squareRoot()
        return 2 * (1 - normalCDF(abs(z)))
    }

    // MARK: - Within-stratum comparison and exact tests (GitHub issue #27).
    //
    // Pain, cravings and sleep all move with the cycle. Comparing "days with the factor" against "days
    // without" across the whole history then mixes in the phase the factor happened to fall in. The
    // engine therefore compares WITHIN the estimated cycle phase: every day is in one stratum, only
    // days of the same stratum are compared with each other, and the strata are combined. With one
    // stratum (no cycle model) every function below gives exactly the unstratified result.
    //
    // The normal approximation is not used for small groups any more: with few days, or a small group,
    // the p-value is the exact permutation probability.

    /// Small-sample bound of the exact rank test: at most this many compared days …
    static let exactRankTestMaxDays = 60
    /// … and at most this many days in the smaller group. Above either bound the tie-corrected normal
    /// approximation is used (both groups of ten or more is the range it is accepted for; with a small
    /// group in a long history it errs on the cautious side).
    static let exactRankTestMaxSmallGroup = 9

    /// One stratum of the severity arm: the two groups of severities that are compared with each other.
    struct RankStratum {
        let present: [Double]
        let absent: [Double]
    }

    /// The combined rank comparison over strata: `u` and `pairs` are summed over the strata, so
    /// `delta` counts only (present, absent) pairs from the SAME stratum.
    struct StratifiedRanks {
        let summaries: [RankSummary]
        /// Σ U_k.
        var u: Double { summaries.reduce(0) { $0 + $1.u } }
        /// Σ m_k·n_k: the number of same-stratum pairs.
        var pairs: Int { summaries.reduce(0) { $0 + $1.m * $1.n } }
        /// Cliff's δ over same-stratum pairs.
        var delta: Double { (2 * u - Double(pairs)) / Double(pairs) }
        /// The z-score of Σ U_k against Σ mean_k and Σ variance_k; `nil` when every value is tied.
        var z: Double? {
            let variance = summaries.reduce(0) { $0 + $1.varianceU }
            guard variance > 0 else { return nil }
            let mean = summaries.reduce(0) { $0 + $1.meanU }
            return (u - mean) / variance.squareRoot()
        }
    }

    /// `nil` when no stratum has both groups.
    static func stratifiedRanks(_ strata: [RankStratum]) -> StratifiedRanks? {
        let summaries = strata.compactMap { rankSummary(present: $0.present, absent: $0.absent) }
        return summaries.isEmpty ? nil : StratifiedRanks(summaries: summaries)
    }

    /// The mean difference within strata, combined with the weights m_k·n_k/(m_k+n_k). One stratum:
    /// the plain `meanDifference`.
    static func stratifiedMeanDifference(_ strata: [RankStratum]) -> Double? {
        let informative = strata.filter { !$0.present.isEmpty && !$0.absent.isEmpty }
        guard !informative.isEmpty else { return nil }
        if informative.count == 1 { return meanDifference(present: informative[0].present, absent: informative[0].absent) }
        var weighted = 0.0, weights = 0.0
        for stratum in informative {
            guard let diff = meanDifference(present: stratum.present, absent: stratum.absent) else { continue }
            let m = Double(stratum.present.count), n = Double(stratum.absent.count)
            let w = m * n / (m + n)
            weighted += w * diff
            weights += w
        }
        return weights > 0 ? weighted / weights : nil
    }

    /// Two-sided p of the stratified rank comparison: exact for a small sample, else the normal
    /// approximation on the summed statistic (Σ U_k against Σ mean_k and Σ variance_k).
    static func stratifiedRankP(_ strata: [RankStratum]) -> Double {
        let informative = strata.filter { !$0.present.isEmpty && !$0.absent.isEmpty }
        guard let ranks = stratifiedRanks(informative) else { return 1.0 }
        let present = informative.reduce(0) { $0 + $1.present.count }
        let absent = informative.reduce(0) { $0 + $1.absent.count }
        if present + absent <= exactRankTestMaxDays, min(present, absent) <= exactRankTestMaxSmallGroup {
            return exactRankP(informative)
        }
        guard let z = ranks.z else { return 1.0 }
        return 2 * (1 - normalCDF(abs(z)))
    }

    /// The exact permutation p of Σ U_k: the share of all ways to hand out the group labels within
    /// each stratum whose statistic lies at least as far from its mean as the observed one. Ties are
    /// handled exactly (mid-ranks). All counting is in whole numbers of 2·U, so no tolerance is needed.
    static func exactRankP(_ strata: [RankStratum]) -> Double {
        // The distribution of 2·ΣU_k as probabilities indexed by the doubled statistic.
        var combined: [Double] = [1.0]
        var observedDoubled = 0
        var totalPairs = 0
        for stratum in strata {
            let m = stratum.present.count, n = stratum.absent.count
            guard m > 0, n > 0, let summary = rankSummary(present: stratum.present, absent: stratum.absent) else { continue }
            let distribution = doubledUDistribution(present: stratum.present, absent: stratum.absent)
            observedDoubled += Int((2 * summary.u).rounded())
            totalPairs += m * n
            var next = [Double](repeating: 0, count: combined.count + distribution.count - 1)
            for (i, p) in combined.enumerated() where p > 0 {
                for (j, q) in distribution.enumerated() where q > 0 {
                    next[i + j] += p * q
                }
            }
            combined = next
        }
        guard totalPairs > 0 else { return 1.0 }
        // Mean of 2·ΣU is Σ m_k·n_k, a whole number.
        let observedDistance = abs(observedDoubled - totalPairs)
        var p = 0.0
        for (value, probability) in combined.enumerated() where abs(value - totalPairs) >= observedDistance {
            p += probability
        }
        return min(p, 1.0)
    }

    /// The exact distribution of 2·U of the PRESENT group in one stratum when the labels are
    /// exchangeable: `result[v]` is the probability that 2·U equals `v` (0 … 2·m·n).
    ///
    /// Counts the subsets of the pooled days by size and doubled rank sum. The counting runs over the
    /// SMALLER group (U of the other group is m·n − U), so the work is days × small group × rank sum.
    static func doubledUDistribution(present W: [Double], absent O: [Double]) -> [Double] {
        let m = W.count, n = O.count
        // Doubled mid-ranks of the pooled values (whole numbers).
        let pooled = (W + O).sorted()
        var doubledRanks = [Int](repeating: 0, count: pooled.count)
        var i = 0
        while i < pooled.count {
            var j = i + 1
            while j < pooled.count, pooled[j] == pooled[i] { j += 1 }
            for k in i..<j { doubledRanks[k] = i + 1 + j }       // 2 × (i + 1 + j) / 2
            i = j
        }
        let countPresent = m <= n
        let size = countPresent ? m : n
        // The largest doubled rank sum `size` days can have.
        let maxSum = doubledRanks.suffix(size).reduce(0, +)
        // ways[c][s]: number of ways to pick c days with doubled rank sum s.
        var ways = [[Double]](repeating: [Double](repeating: 0, count: maxSum + 1), count: size + 1)
        ways[0][0] = 1
        var seen = 0
        var reachable = 0          // largest sum reachable so far
        for rank in doubledRanks {
            seen += 1
            reachable = min(maxSum, reachable + rank)
            let upper = min(seen, size)
            if upper >= 1 {
                for c in stride(from: upper, through: 1, by: -1) {
                    if rank > reachable { continue }
                    for sum in stride(from: reachable, through: rank, by: -1) {
                        let add = ways[c - 1][sum - rank]
                        if add != 0 { ways[c][sum] += add }
                    }
                }
            }
        }
        let total = ways[size].reduce(0, +)
        var result = [Double](repeating: 0, count: 2 * m * n + 1)
        let base = size * (size + 1)          // 2 × size(size+1)/2
        for sum in 0...maxSum {
            let count = ways[size][sum]
            guard count > 0 else { continue }
            let doubledU = sum - base                     // 2·U of the counted group
            let presentValue = countPresent ? doubledU : 2 * m * n - doubledU
            if presentValue >= 0, presentValue < result.count { result[presentValue] += count / total }
        }
        return result
    }

    // MARK: - Day-to-day dependence (GitHub issue #27).
    //
    // The tests above treat every day as a new, independent observation. Pain today resembles pain
    // yesterday, and habits come in runs too. When BOTH series persist, twenty days hold the information
    // of far fewer, and two unrelated series line up by chance much more often than the p-value says.
    //
    // The correction is the usual effective-sample-size one: with correlations rx(k) and ry(k) between days
    // that lie k days apart, two unrelated series have an association whose variance grows by
    // 1 + 2·Σ rx(k)·ry(k). The z-score of the rank comparison is divided by the square root of that factor,
    // and the pair keeps the larger of its own p-value and the one from this z. A factor that does not
    // persist or a target that does not changes nothing. The p-value can only grow, so the correction can
    // only remove findings.
    //
    // Why more than the day before (k = 1): a slow drift over weeks with day-to-day noise on top looks only
    // mildly persistent from one day to the next. With k = 1 alone, 19.5 % of the simulated loggers had a
    // chance finding after 200 days; with the sum it is at most 2 %.

    /// One compared day of a pair, for the dependence estimate.
    struct PairedDay {
        /// The stratum the pair is compared in: the factor is taken as deviation from its mean there.
        let stratum: Int
        /// The cycle phase of the day: the target is taken as deviation from its mean there. The same as
        /// `stratum` for every factor except the phase itself, which is compared in ONE stratum.
        let level: Int
        /// Calendar day as a running number: neighbours differ by one.
        let dayNumber: Int
        let isPresent: Bool
        /// The severity, or 1/0 for logged / not logged.
        let value: Double
    }

    /// An estimated correlation above this counts as this (keeps the factor finite).
    static let maxPersistence = 0.95
    /// With fewer pairs of days at a distance, the correlation at that distance is not estimated.
    static let minDayPairs = 5
    /// The longest distance in days that is looked at.
    static let maxDependenceLag = 14

    /// The factor by which day-to-day dependence inflates the variance of the pair's statistic, >= 1.
    /// `days` are the compared days in ascending order. A level that only follows the cycle phase is not
    /// persistence: for a lifestyle factor it is held fixed by the comparison, and for the phase factor it
    /// is the very difference that is tested.
    static func varianceInflation(_ days: [PairedDay], strataCount: Int) -> Double {
        guard let first = days.first?.dayNumber, let last = days.last?.dayNumber else { return 1 }
        var stratumDays = [Double](repeating: 0, count: strataCount), stratumPresent = stratumDays
        var levelDays = stratumDays, levelSum = stratumDays
        for day in days {
            stratumDays[day.stratum] += 1
            stratumPresent[day.stratum] += day.isPresent ? 1 : 0
            levelDays[day.level] += 1
            levelSum[day.level] += day.value
        }
        // Both series by calendar day; a day that is not compared stays a gap.
        let span = last - first + 1
        var x = [Double](repeating: 0, count: span), y = x
        var isCompared = [Bool](repeating: false, count: span)
        var squaresX = 0.0, squaresY = 0.0
        for day in days {
            let index = day.dayNumber - first
            x[index] = (day.isPresent ? 1.0 : 0.0) - stratumPresent[day.stratum] / stratumDays[day.stratum]
            y[index] = day.value - levelSum[day.level] / levelDays[day.level]
            isCompared[index] = true
            squaresX += x[index] * x[index]
            squaresY += y[index] * y[index]
        }
        guard squaresX > 0, squaresY > 0 else { return 1 }

        // Sum rx(k)·ry(k) up to the first distance where one of them is gone. Only persistence counts: an
        // alternating series (negative correlation) is treated as independent.
        var sum = 1.0, fromNeighbours = 1.0
        for lag in 1...maxDependenceLag {
            var productsX = 0.0, productsY = 0.0, pairs = 0
            for index in stride(from: lag, to: span, by: 1) where isCompared[index] && isCompared[index - lag] {
                productsX += x[index] * x[index - lag]
                productsY += y[index] * y[index - lag]
                pairs += 1
            }
            guard pairs >= minDayPairs else { break }
            // Mean product of the day pairs over the mean square of a day.
            let scale = Double(days.count) / Double(pairs)
            let product = min(max(scale * productsX / squaresX, 0), maxPersistence)
                * min(max(scale * productsY / squaresY, 0), maxPersistence)
            guard product > 0 else { break }
            // From the neighbouring days alone, for a dependence that fades evenly (r, r², r³, …). In a
            // short log the sum over the distances comes out too small, so the larger one counts.
            if lag == 1 { fromNeighbours = (1 + product) / (1 - product) }
            sum += 2 * product
        }
        return max(sum, fromNeighbours)
    }

    /// The two-sided p of the rank comparison when its z-score is divided by the square root of
    /// `inflation`. The engine takes the larger of this and the pair's own p-value.
    static func dependentRankP(_ ranks: StratifiedRanks, inflation: Double) -> Double {
        guard let z = ranks.z else { return 1.0 }
        return 2 * (1 - normalCDF(abs(z) / inflation.squareRoot()))
    }

    /// One stratum of the presence arm: a 2×2 table (a: factor & target, b: factor & no target,
    /// c: no factor & target, d: neither).
    struct TableStratum: Equatable {
        let a: Int, b: Int, c: Int, d: Int
        var factorDays: Int { a + b }
        var otherDays: Int { c + d }
        var total: Int { a + b + c + d }
    }

    /// The Mantel–Haenszel risk difference: the within-stratum differences combined with the weights
    /// n1·n0/N. One stratum: the plain `riskDifference`.
    static func stratifiedRiskDifference(_ strata: [TableStratum]) -> Double? {
        let informative = strata.filter { $0.factorDays > 0 && $0.otherDays > 0 }
        guard !informative.isEmpty else { return nil }
        if informative.count == 1 {
            let t = informative[0]
            return riskDifference(a: t.a, b: t.b, c: t.c, d: t.d)
        }
        var weighted = 0.0, weights = 0.0
        for t in informative {
            guard let diff = riskDifference(a: t.a, b: t.b, c: t.c, d: t.d) else { continue }
            let w = Double(t.factorDays) * Double(t.otherDays) / Double(t.total)
            weighted += w * diff
            weights += w
        }
        return weights > 0 ? weighted / weights : nil
    }

    /// The Mantel–Haenszel risk ratio: Σ a·n0/N over Σ c·n1/N. `nil` when the target was never logged
    /// on a comparison day. One stratum: the plain `riskRatio`.
    static func stratifiedRiskRatio(_ strata: [TableStratum]) -> Double? {
        let informative = strata.filter { $0.factorDays > 0 && $0.otherDays > 0 }
        guard !informative.isEmpty else { return nil }
        if informative.count == 1 {
            let t = informative[0]
            return riskRatio(a: t.a, b: t.b, c: t.c, d: t.d)
        }
        var numerator = 0.0, denominator = 0.0
        for t in informative {
            numerator += Double(t.a) * Double(t.otherDays) / Double(t.total)
            denominator += Double(t.c) * Double(t.factorDays) / Double(t.total)
        }
        return denominator > 0 ? numerator / denominator : nil
    }

    /// The exact two-sided p of the stratified tables (the exact form of the Cochran–Mantel–Haenszel
    /// test): the distribution of Σ a_k with every table's margins fixed is the convolution of the
    /// hypergeometric distributions; p sums the outcomes that are at most as probable as the observed
    /// one, as `fisherExactTwoTailed` does. One stratum: exactly `fisherExactTwoTailed`.
    static func stratifiedExactTableP(_ strata: [TableStratum]) -> Double {
        let informative = strata.filter { $0.factorDays > 0 && $0.otherDays > 0 }
        guard !informative.isEmpty else { return 1.0 }
        if informative.count == 1 {
            let t = informative[0]
            return fisherExactTwoTailed(a: t.a, b: t.b, c: t.c, d: t.d)
        }
        var combined: [Double] = [1.0]
        var observed = 0
        for t in informative {
            let r1 = t.factorDays, r2 = t.otherDays, c1 = t.a + t.c
            let aMin = max(0, c1 - r2), aMax = min(r1, c1)
            guard aMin <= aMax else { continue }
            var distribution: [Double] = []
            for ai in aMin...aMax {
                distribution.append(hypergeometricProbability(a: ai, b: r1 - ai, c: c1 - ai, d: r2 - (c1 - ai)))
            }
            observed += t.a - aMin
            var next = [Double](repeating: 0, count: combined.count + distribution.count - 1)
            for (i, p) in combined.enumerated() where p > 0 {
                for (j, q) in distribution.enumerated() where q > 0 {
                    next[i + j] += p * q
                }
            }
            combined = next
        }
        guard observed < combined.count else { return 1.0 }
        let observedProbability = combined[observed]
        var total = 0.0
        for probability in combined where probability <= observedProbability * (1 + 1e-7) { total += probability }
        return min(total, 1.0)
    }

    // MARK: - Benjamini–Hochberg step-up at q — the FDR pass set over the FULL p-value set (D-06).

    /// Indices whose p passes BH-FDR at `q`. Sort ascending (stable by index), find the largest rank k
    /// with p_(k) ≤ (k/K)·q, return all indices with rank ≤ k. Empty input → empty set.
    static func benjaminiHochbergPasses(_ pValues: [Double], q: Double = 0.10) -> Set<Int> {
        let k = pValues.count
        guard k > 0 else { return [] }
        // Ascending by value; ties broken by original index for a stable, deterministic order.
        let order = pValues.indices.sorted {
            pValues[$0] != pValues[$1] ? pValues[$0] < pValues[$1] : $0 < $1
        }
        var maxRank = -1
        for (rankZeroBased, idx) in order.enumerated() {
            let rank = rankZeroBased + 1
            if pValues[idx] <= (Double(rank) / Double(k)) * q { maxRank = rankZeroBased }
        }
        guard maxRank >= 0 else { return [] }
        return Set(order.prefix(maxRank + 1))
    }

    // MARK: - Confidence band (post-hard-gate). Floors are PARAMETERS — no literals leak to callers (D-05/D-08).

    /// `.none` unless passedFDR && effectMag ≥ mediumFloor && n ≥ `minN`. `.high` needs n ≥ `highSampleFloor`
    /// & a large effect; else `.medium` (n ≥ `mediumSampleFloor`) / `.low`. Return type is the existing
    /// public `InsightConfidence`.
    ///
    /// SINGLE SOURCE OF TRUTH (WR-01): the gate floor `minN` is a PARAMETER — the caller supplies
    /// `HonestyGate.minSample(for: .correlation)` so there is exactly ONE literal `10`, in `HonestyGate`.
    /// No second copy here that could silently drift from the gate. The band floors `highSampleFloor`/
    /// `mediumSampleFloor` are likewise named parameters (IN-01) so no numeric literal is buried in the body.
    static func confidence(
        effectMag: Double,
        n: Int,
        minN: Int,
        mediumFloor: Double,
        largeFloor: Double,
        passedFDR: Bool,
        highSampleFloor: Int = 30,
        mediumSampleFloor: Int = 20
    ) -> InsightConfidence {
        guard passedFDR, effectMag >= mediumFloor, n >= minN else { return .none }
        if n >= highSampleFloor && effectMag >= largeFloor { return .high }
        if n >= mediumSampleFloor { return .medium }
        return .low
    }
}
