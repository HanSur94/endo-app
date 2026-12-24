// EndoInsights (:insights) — CorrelationStats: the pure statistical math the correlation engine stands on.
//
// The 1:1 Kotlin mirror of `EndoInsights/Sources/EndoInsights/CorrelationStats.swift` (Phase 7 / D-01..18).
// A package-internal set of pure, deterministic helpers — each independently unit-tested against
// hand-computed known values (CorrelationStatsTests) BEFORE any insight is built on it. Mirrors Swift's
// "never coerce empty to 0" honesty invariant (`return null` on empty groups / unobserved arms).
//
// Determinism: every function is pure Double/Int arithmetic — NO clock, NO UUID, NO RNG, NO map-iteration
// dependence (the BH sort is keyed by value then original index). The two libm functions Swift reaches for
// (`lgamma`, `erf`) do not exist on Kotlin/JVM; they are hand-rolled in `SpecialFunctions` and golden-gated
// against Swift/libm within a documented tolerance (~1e-9 relative) — so Fisher/Mann-Whitney parity is
// TOLERANCE-based, not bit-exact. See `SpecialFunctionsGoldenTests` + `stats-goldens.json`.
//
// kotlin.math and `Math.rint` only: no platform runtime (BoundaryLintTests guards the boundary).
package com.endoapp.insights

import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.sqrt

/**
 * Pure statistical helpers for the correlation engine — the Kotlin `object` mirror of Swift's
 * `enum CorrelationStats` (an uninstantiable namespace of static functions).
 */
object CorrelationStats {

    // MARK: - Cliff's delta — (#{w>o} − #{w<o}) / (m·n), range [-1,+1], ties contribute 0 (D-01).

    /** Cliff's delta over factor-present severities [W] and factor-absent severities [O].
     *  `null` on either empty group (never coerce to 0). One rank pass ([rankSummary], issue #29). */
    fun cliffsDelta(present: List<Double>, absent: List<Double>): Double? =
        rankSummary(present, absent)?.cliffsDelta

    // MARK: - One rank pass for both rank statistics (GitHub issue #29).

    /** What ONE sort of the pooled values yields: U of the present group (ties count half) and the tie
     *  term of its variance. Mirrors Swift `CorrelationStats.RankSummary`. */
    class RankSummary(val m: Int, val n: Int, val u: Double, val tieSum: Double) {
        /** (#{w>o} − #{w<o}) / (m·n) = (2U − m·n) / (m·n). */
        val cliffsDelta: Double get() = (2 * u - (m * n).toDouble()) / (m * n).toDouble()
        val meanU: Double get() = (m * n).toDouble() / 2.0

        /** σ_U² = (m·n/12)·((m+n+1) − Σ(t³−t)/((m+n)(m+n−1))). */
        val varianceU: Double
            get() {
                val total = (m + n).toDouble()
                val tieTerm = if (total > 1) tieSum / (total * (total - 1)) else 0.0
                return ((m * n).toDouble() / 12.0) * ((total + 1) - tieTerm)
            }
    }

    /** `null` on either empty group. U = (rank sum of the present group) − m(m+1)/2 with mid-ranks,
     *  which equals #{w>o} + 0.5·#{w==o} exactly (every term is a multiple of 0.5). */
    fun rankSummary(present: List<Double>, absent: List<Double>): RankSummary? {
        val m = present.size
        val n = absent.size
        if (m <= 0 || n <= 0) return null
        // (value, isPresent), ascending by value.
        val pooled = (present.map { it to true } + absent.map { it to false }).sortedBy { it.first }
        var rankSum = 0.0
        var tieSum = 0.0
        var i = 0
        while (i < pooled.size) {
            var j = i + 1
            while (j < pooled.size && pooled[j].first == pooled[i].first) j += 1
            val t = (j - i).toDouble()
            tieSum += t * t * t - t
            // Mid-rank of the tie group at 1-based ranks i+1 … j.
            val midRank = ((i + 1) + j).toDouble() / 2.0
            var presentInGroup = 0
            for (k in i until j) if (pooled[k].second) presentInGroup += 1
            rankSum += midRank * presentInGroup.toDouble()
            i = j
        }
        val u = rankSum - (m.toDouble() * (m + 1).toDouble()) / 2.0
        return RankSummary(m = m, n = n, u = u, tieSum = tieSum)
    }

    // MARK: - Mean difference — mean(W) − mean(O); null on either empty (D-07 headline).

    fun meanDifference(present: List<Double>, absent: List<Double>): Double? {
        if (present.isEmpty() || absent.isEmpty()) return null
        val meanW = present.sum() / present.size.toDouble()
        val meanO = absent.sum() / absent.size.toDouble()
        return meanW - meanO
    }

    // MARK: - Risk difference / risk ratio over a 2×2 (D-02). An empty arm is UNOBSERVED, never 0.

    /** P(symptom|factor) − P(symptom|no factor). `null` when either arm (a+b or c+d) is unobserved. */
    fun riskDifference(a: Int, b: Int, c: Int, d: Int): Double? {
        if (a + b <= 0 || c + d <= 0) return null
        return a.toDouble() / (a + b).toDouble() - c.toDouble() / (c + d).toDouble()
    }

    /** [P(symptom|factor)] / [P(symptom|no factor)] — the "lift". `null` when the reference rate is 0. */
    fun riskRatio(a: Int, b: Int, c: Int, d: Int): Double? {
        if (a + b <= 0 || c + d <= 0) return null
        val reference = c.toDouble() / (c + d).toDouble()
        if (reference <= 0.0) return null
        return (a.toDouble() / (a + b).toDouble()) / reference
    }

    // MARK: - Fisher's exact two-tailed (2×2). Hypergeometric sum via log-factorials (no overflow).

    /** log C(n, k) via the hand-rolled `SpecialFunctions.lgamma`. */
    private fun lnChoose(n: Int, k: Int): Double {
        if (k < 0 || k > n) return Double.NEGATIVE_INFINITY
        return SpecialFunctions.lgamma((n + 1).toDouble()) -
            SpecialFunctions.lgamma((k + 1).toDouble()) -
            SpecialFunctions.lgamma((n - k + 1).toDouble())
    }

    /** P(table) under the hypergeometric null: C(a+b,a)·C(c+d,c) / C(n, a+c). */
    private fun hypergeometricProbability(a: Int, b: Int, c: Int, d: Int): Double {
        val n = a + b + c + d
        val lnP = lnChoose(a + b, a) + lnChoose(c + d, c) - lnChoose(n, a + c)
        return exp(lnP)
    }

    /** Two-tailed p = Σ P(table') over all margin-preserving tables whose probability ≤ P(observed).
     *  Iterates the upper-left cell `a` over its feasible range given fixed margins. */
    fun fisherExactTwoTailed(a: Int, b: Int, c: Int, d: Int): Double {
        val r1 = a + b // row 1 total
        val r2 = c + d // row 2 total
        val c1 = a + c // col 1 total
        if (r1 < 0 || r2 < 0 || c1 < 0) return 1.0

        val observed = hypergeometricProbability(a = a, b = b, c = c, d = d)
        // a ranges over max(0, c1 − r2) … min(r1, c1) so all four cells stay non-negative.
        val aMin = maxOf(0, c1 - r2)
        val aMax = minOf(r1, c1)
        if (aMin > aMax) return 1.0

        var total = 0.0
        for (ai in aMin..aMax) {
            val bi = r1 - ai
            val ci = c1 - ai
            val di = r2 - ci
            val p = hypergeometricProbability(a = ai, b = bi, c = ci, d = di)
            // Tiny epsilon so the observed table's own probability (and equal-probability mirrors) are included.
            if (p <= observed * (1 + 1e-7)) total += p
        }
        return minOf(total, 1.0)
    }

    // MARK: - Standard-normal CDF — Φ(x) = 0.5·(1 + erf(x/√2)); erf via SpecialFunctions.

    fun normalCDF(x: Double): Double = SpecialFunctions.normalCDF(x)

    // MARK: - Mann–Whitney U normal-approx p (tie-corrected σ_U, NO continuity correction).

    /** U = #{w>o} + 0.5·#{w==o}; z = (U − μ_U)/σ_U with tie-corrected σ_U; p = 2·(1 − Φ(|z|)).
     *  Degenerate σ_U (e.g. all-tied pooled values) → defined sentinel p = 1.0.
     *
     *  NO CONTINUITY CORRECTION (WR-03): the numerator is `U − μ_U` with no `±0.5` term. This matches
     *  `scipy.stats.mannwhitneyu(method='asymptotic', use_continuity=False)`. The no-continuity form gives a
     *  slightly SMALLER p (slightly more permissive); the downstream three-AND gate is the real backstop. */
    fun mannWhitneyP(present: List<Double>, absent: List<Double>): Double {
        val summary = rankSummary(present, absent) ?: return 1.0
        return mannWhitneyP(summary)
    }

    fun mannWhitneyP(summary: RankSummary): Double {
        val varianceU = summary.varianceU
        if (varianceU <= 0.0) return 1.0
        val z = (summary.u - summary.meanU) / sqrt(varianceU)
        return 2 * (1 - normalCDF(abs(z)))
    }

    // MARK: - Within-stratum comparison and exact tests (GitHub issue #27).
    //
    // Mirrors the Swift section of the same name line by line. The comparison is made WITHIN the estimated
    // cycle phase: every day is in one stratum, only days of the same stratum are compared, and the strata
    // are combined. With one stratum every function gives exactly the unstratified result. For small
    // samples the p-value is the exact permutation probability, not the normal approximation.

    /** Small-sample bound of the exact rank test: at most this many compared days … */
    const val exactRankTestMaxDays: Int = 60

    /** … and at most this many days in the smaller group. */
    const val exactRankTestMaxSmallGroup: Int = 9

    /** One stratum of the severity arm. */
    class RankStratum(val present: List<Double>, val absent: List<Double>)

    /** The combined rank comparison over strata. */
    class StratifiedRanks(val summaries: List<RankSummary>) {
        val u: Double get() = summaries.fold(0.0) { acc, s -> acc + s.u }
        val pairs: Int get() = summaries.fold(0) { acc, s -> acc + s.m * s.n }
        val delta: Double get() = (2 * u - pairs.toDouble()) / pairs.toDouble()

        /** The z-score of Σ U_k against Σ mean_k and Σ variance_k; `null` when every value is tied. */
        val z: Double?
            get() {
                val variance = summaries.fold(0.0) { acc, s -> acc + s.varianceU }
                if (variance <= 0.0) return null
                val mean = summaries.fold(0.0) { acc, s -> acc + s.meanU }
                return (u - mean) / sqrt(variance)
            }
    }

    fun stratifiedRanks(strata: List<RankStratum>): StratifiedRanks? {
        val summaries = strata.mapNotNull { rankSummary(it.present, it.absent) }
        return if (summaries.isEmpty()) null else StratifiedRanks(summaries)
    }

    /** The mean difference within strata, combined with the weights m·n/(m+n). One stratum: the plain
     *  [meanDifference]. */
    fun stratifiedMeanDifference(strata: List<RankStratum>): Double? {
        val informative = strata.filter { it.present.isNotEmpty() && it.absent.isNotEmpty() }
        if (informative.isEmpty()) return null
        if (informative.size == 1) return meanDifference(informative[0].present, informative[0].absent)
        var weighted = 0.0
        var weights = 0.0
        for (stratum in informative) {
            val diff = meanDifference(stratum.present, stratum.absent) ?: continue
            val m = stratum.present.size.toDouble()
            val n = stratum.absent.size.toDouble()
            val w = m * n / (m + n)
            weighted += w * diff
            weights += w
        }
        return if (weights > 0) weighted / weights else null
    }

    /** Two-sided p of the stratified rank comparison: exact for a small sample, else the normal
     *  approximation on the summed statistic. */
    fun stratifiedRankP(strata: List<RankStratum>): Double {
        val informative = strata.filter { it.present.isNotEmpty() && it.absent.isNotEmpty() }
        val ranks = stratifiedRanks(informative) ?: return 1.0
        val present = informative.sumOf { it.present.size }
        val absent = informative.sumOf { it.absent.size }
        if (present + absent <= exactRankTestMaxDays && minOf(present, absent) <= exactRankTestMaxSmallGroup) {
            return exactRankP(informative)
        }
        val z = ranks.z ?: return 1.0
        return 2 * (1 - normalCDF(abs(z)))
    }

    /** The exact permutation p of Σ U_k. All counting is in whole numbers of 2·U. */
    fun exactRankP(strata: List<RankStratum>): Double {
        var combined = doubleArrayOf(1.0)
        var observedDoubled = 0
        var totalPairs = 0
        for (stratum in strata) {
            val m = stratum.present.size
            val n = stratum.absent.size
            if (m <= 0 || n <= 0) continue
            val summary = rankSummary(stratum.present, stratum.absent) ?: continue
            val distribution = doubledUDistribution(stratum.present, stratum.absent)
            observedDoubled += Math.rint(2 * summary.u).toInt()
            totalPairs += m * n
            val next = DoubleArray(combined.size + distribution.size - 1)
            for (i in combined.indices) {
                val p = combined[i]
                if (p <= 0) continue
                for (j in distribution.indices) {
                    val q = distribution[j]
                    if (q > 0) next[i + j] += p * q
                }
            }
            combined = next
        }
        if (totalPairs <= 0) return 1.0
        val observedDistance = abs(observedDoubled - totalPairs)
        var p = 0.0
        for (value in combined.indices) {
            if (abs(value - totalPairs) >= observedDistance) p += combined[value]
        }
        return minOf(p, 1.0)
    }

    /** The exact distribution of 2·U of the PRESENT group in one stratum when the labels are
     *  exchangeable: `result[v]` is the probability that 2·U equals `v` (0 … 2·m·n). */
    fun doubledUDistribution(present: List<Double>, absent: List<Double>): DoubleArray {
        val m = present.size
        val n = absent.size
        val pooled = (present + absent).sorted()
        val doubledRanks = IntArray(pooled.size)
        var i = 0
        while (i < pooled.size) {
            var j = i + 1
            while (j < pooled.size && pooled[j] == pooled[i]) j += 1
            for (k in i until j) doubledRanks[k] = i + 1 + j
            i = j
        }
        val countPresent = m <= n
        val size = if (countPresent) m else n
        var maxSum = 0
        for (k in (doubledRanks.size - size) until doubledRanks.size) maxSum += doubledRanks[k]
        val ways = Array(size + 1) { DoubleArray(maxSum + 1) }
        ways[0][0] = 1.0
        var seen = 0
        var reachable = 0
        for (rank in doubledRanks) {
            seen += 1
            reachable = minOf(maxSum, reachable + rank)
            val upper = minOf(seen, size)
            for (c in upper downTo 1) {
                if (rank > reachable) continue
                for (sum in reachable downTo rank) {
                    val add = ways[c - 1][sum - rank]
                    if (add != 0.0) ways[c][sum] += add
                }
            }
        }
        var total = 0.0
        for (v in ways[size]) total += v
        val result = DoubleArray(2 * m * n + 1)
        val base = size * (size + 1)
        for (sum in 0..maxSum) {
            val count = ways[size][sum]
            if (count <= 0) continue
            val doubledU = sum - base
            val presentValue = if (countPresent) doubledU else 2 * m * n - doubledU
            if (presentValue >= 0 && presentValue < result.size) result[presentValue] += count / total
        }
        return result
    }

    // MARK: - Day-to-day dependence (GitHub issue #27).
    //
    // Mirrors the Swift section of the same name line by line; the reasoning is written there. With
    // correlations rx(k) and ry(k) between days that lie k days apart, two unrelated series have an
    // association whose variance grows by 1 + 2·Σ rx(k)·ry(k). The z-score of the rank comparison is divided
    // by the square root of that factor, and the pair keeps the larger of its own p-value and the one from
    // this z. The p-value can only grow, so the correction can only remove findings.

    /** One compared day of a pair, for the dependence estimate. [stratum]: where the pair is compared; the
     *  factor is taken as deviation from its mean there. [level]: the cycle phase of the day; the target is
     *  taken as deviation from its mean there (the same as [stratum] except for the phase factor itself).
     *  [dayNumber]: neighbouring calendar days differ by one. [value]: the severity, or 1/0 for logged / not
     *  logged. */
    class PairedDay(val stratum: Int, val level: Int, val dayNumber: Long, val isPresent: Boolean, val value: Double)

    /** An estimated correlation above this counts as this (keeps the factor finite). */
    const val maxPersistence: Double = 0.95

    /** With fewer pairs of days at a distance, the correlation at that distance is not estimated. */
    const val minDayPairs: Int = 5

    /** The longest distance in days that is looked at. */
    const val maxDependenceLag: Int = 14

    /** The factor by which day-to-day dependence inflates the variance of the pair's statistic, >= 1.
     *  [days] are the compared days in ascending order. A level that only follows the cycle phase is not
     *  persistence: for a lifestyle factor it is held fixed by the comparison, and for the phase factor it is
     *  the very difference that is tested. */
    fun varianceInflation(days: List<PairedDay>, strataCount: Int): Double {
        if (days.isEmpty()) return 1.0
        val first = days.first().dayNumber
        val stratumDays = DoubleArray(strataCount)
        val stratumPresent = DoubleArray(strataCount)
        val levelDays = DoubleArray(strataCount)
        val levelSum = DoubleArray(strataCount)
        for (day in days) {
            stratumDays[day.stratum] += 1.0
            stratumPresent[day.stratum] += if (day.isPresent) 1.0 else 0.0
            levelDays[day.level] += 1.0
            levelSum[day.level] += day.value
        }
        // Both series by calendar day; a day that is not compared stays a gap.
        val span = (days.last().dayNumber - first).toInt() + 1
        val x = DoubleArray(span)
        val y = DoubleArray(span)
        val isCompared = BooleanArray(span)
        var squaresX = 0.0
        var squaresY = 0.0
        for (day in days) {
            val index = (day.dayNumber - first).toInt()
            x[index] = (if (day.isPresent) 1.0 else 0.0) - stratumPresent[day.stratum] / stratumDays[day.stratum]
            y[index] = day.value - levelSum[day.level] / levelDays[day.level]
            isCompared[index] = true
            squaresX += x[index] * x[index]
            squaresY += y[index] * y[index]
        }
        if (squaresX <= 0.0 || squaresY <= 0.0) return 1.0

        // Sum rx(k)·ry(k) up to the first distance where one of them is gone. Only persistence counts: an
        // alternating series (negative correlation) is treated as independent.
        var sum = 1.0
        var fromNeighbours = 1.0
        for (lag in 1..maxDependenceLag) {
            var productsX = 0.0
            var productsY = 0.0
            var pairs = 0
            for (index in lag until span) {
                if (!isCompared[index] || !isCompared[index - lag]) continue
                productsX += x[index] * x[index - lag]
                productsY += y[index] * y[index - lag]
                pairs += 1
            }
            if (pairs < minDayPairs) break
            // Mean product of the day pairs over the mean square of a day.
            val scale = days.size.toDouble() / pairs.toDouble()
            val product = minOf(maxOf(scale * productsX / squaresX, 0.0), maxPersistence) *
                minOf(maxOf(scale * productsY / squaresY, 0.0), maxPersistence)
            if (product <= 0.0) break
            // From the neighbouring days alone, for a dependence that fades evenly (r, r², r³, …). In a
            // short log the sum over the distances comes out too small, so the larger one counts.
            if (lag == 1) fromNeighbours = (1 + product) / (1 - product)
            sum += 2 * product
        }
        return maxOf(sum, fromNeighbours)
    }

    /** The two-sided p of the rank comparison when its z-score is divided by the square root of
     *  [inflation]. The engine takes the larger of this and the pair's own p-value. */
    fun dependentRankP(ranks: StratifiedRanks, inflation: Double): Double {
        val z = ranks.z ?: return 1.0
        return 2 * (1 - normalCDF(abs(z) / sqrt(inflation)))
    }

    /** One stratum of the presence arm: a 2×2 table. */
    data class TableStratum(val a: Int, val b: Int, val c: Int, val d: Int) {
        val factorDays: Int get() = a + b
        val otherDays: Int get() = c + d
        val total: Int get() = a + b + c + d
    }

    /** The Mantel–Haenszel risk difference (weights n1·n0/N). One stratum: the plain [riskDifference]. */
    fun stratifiedRiskDifference(strata: List<TableStratum>): Double? {
        val informative = strata.filter { it.factorDays > 0 && it.otherDays > 0 }
        if (informative.isEmpty()) return null
        if (informative.size == 1) {
            val t = informative[0]
            return riskDifference(t.a, t.b, t.c, t.d)
        }
        var weighted = 0.0
        var weights = 0.0
        for (t in informative) {
            val diff = riskDifference(t.a, t.b, t.c, t.d) ?: continue
            val w = t.factorDays.toDouble() * t.otherDays.toDouble() / t.total.toDouble()
            weighted += w * diff
            weights += w
        }
        return if (weights > 0) weighted / weights else null
    }

    /** The Mantel–Haenszel risk ratio. One stratum: the plain [riskRatio]. */
    fun stratifiedRiskRatio(strata: List<TableStratum>): Double? {
        val informative = strata.filter { it.factorDays > 0 && it.otherDays > 0 }
        if (informative.isEmpty()) return null
        if (informative.size == 1) {
            val t = informative[0]
            return riskRatio(t.a, t.b, t.c, t.d)
        }
        var numerator = 0.0
        var denominator = 0.0
        for (t in informative) {
            numerator += t.a.toDouble() * t.otherDays.toDouble() / t.total.toDouble()
            denominator += t.c.toDouble() * t.factorDays.toDouble() / t.total.toDouble()
        }
        return if (denominator > 0) numerator / denominator else null
    }

    /** The exact two-sided p of the stratified tables (the exact form of the Cochran–Mantel–Haenszel
     *  test). One stratum: exactly [fisherExactTwoTailed]. */
    fun stratifiedExactTableP(strata: List<TableStratum>): Double {
        val informative = strata.filter { it.factorDays > 0 && it.otherDays > 0 }
        if (informative.isEmpty()) return 1.0
        if (informative.size == 1) {
            val t = informative[0]
            return fisherExactTwoTailed(t.a, t.b, t.c, t.d)
        }
        var combined = doubleArrayOf(1.0)
        var observed = 0
        for (t in informative) {
            val r1 = t.factorDays
            val r2 = t.otherDays
            val c1 = t.a + t.c
            val aMin = maxOf(0, c1 - r2)
            val aMax = minOf(r1, c1)
            if (aMin > aMax) continue
            val distribution = DoubleArray(aMax - aMin + 1) { offset ->
                val ai = aMin + offset
                hypergeometricProbability(a = ai, b = r1 - ai, c = c1 - ai, d = r2 - (c1 - ai))
            }
            observed += t.a - aMin
            val next = DoubleArray(combined.size + distribution.size - 1)
            for (i in combined.indices) {
                val p = combined[i]
                if (p <= 0) continue
                for (j in distribution.indices) {
                    val q = distribution[j]
                    if (q > 0) next[i + j] += p * q
                }
            }
            combined = next
        }
        if (observed >= combined.size) return 1.0
        val observedProbability = combined[observed]
        var total = 0.0
        for (probability in combined) if (probability <= observedProbability * (1 + 1e-7)) total += probability
        return minOf(total, 1.0)
    }

    // MARK: - Benjamini–Hochberg step-up at q — the FDR pass set over the FULL p-value set (D-06).

    /** Indices whose p passes BH-FDR at [q]. Sort ascending (stable by original index), find the largest
     *  rank k with p_(k) ≤ (k/K)·q, return all indices with rank ≤ k. Empty input → empty set. */
    fun benjaminiHochbergPasses(pValues: List<Double>, q: Double = 0.10): Set<Int> {
        val k = pValues.size
        if (k <= 0) return emptySet()
        // Ascending by value; ties broken by original index — a stable, deterministic order that reproduces
        // Swift's `p[$0] != p[$1] ? p[$0] < p[$1] : $0 < $1`.
        val order = pValues.indices.sortedWith(compareBy({ pValues[it] }, { it }))
        var maxRank = -1
        for ((rankZeroBased, idx) in order.withIndex()) {
            val rank = rankZeroBased + 1
            if (pValues[idx] <= (rank.toDouble() / k.toDouble()) * q) maxRank = rankZeroBased
        }
        if (maxRank < 0) return emptySet()
        return order.take(maxRank + 1).toSet()
    }

    // MARK: - Confidence band (post-hard-gate). Floors are PARAMETERS — no literals leak to callers.

    /** NONE unless passedFDR && effectMag ≥ mediumFloor && n ≥ [minN]. HIGH needs n ≥ [highSampleFloor]
     *  & a large effect; else MEDIUM (n ≥ [mediumSampleFloor]) / LOW. Returns the public [InsightConfidence].
     *
     *  SSOT (WR-01): the gate floor [minN] is a PARAMETER — the caller supplies
     *  `HonestyGate.minSample(for: .correlation)` so there is exactly ONE literal `10`, in HonestyGate.
     *  The band floors are likewise named parameters so no numeric literal is buried in the body. */
    fun confidence(
        effectMag: Double,
        n: Int,
        minN: Int,
        mediumFloor: Double,
        largeFloor: Double,
        passedFDR: Boolean,
        highSampleFloor: Int = 30,
        mediumSampleFloor: Int = 20,
    ): InsightConfidence {
        if (!(passedFDR && effectMag >= mediumFloor && n >= minN)) return InsightConfidence.NONE
        if (n >= highSampleFloor && effectMag >= largeFloor) return InsightConfidence.HIGH
        if (n >= mediumSampleFloor) return InsightConfidence.MEDIUM
        return InsightConfidence.LOW
    }
}
