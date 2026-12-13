import Foundation
import SwiftUI

// MARK: - Analytics Data Structures

struct TrendPoint: Identifiable, Hashable {
    let id: UUID
    let date: Date
    let rawWeightKg: Double
    let trendWeightKg: Double
    let prior30dTrendKg: Double?
    let note: String

    var deltaKg: Double { rawWeightKg - trendWeightKg }
}

struct VarianceSegmentPoint: Identifiable {
    let id: String
    let seriesId: Int
    let date: Date
    let trendKg: Double
    let baselineKg: Double
    let isFavorable: Bool
}

struct WeightMilestone: Identifiable {
    let index: Int
    let totalCount: Int
    let startWeightKg: Double
    let targetWeightKg: Double
    let progress: Double
    let isCompleted: Bool
    let isCurrent: Bool
    let completedDate: Date?

    var id: Int { index }
}

struct BMICategoryInfo: Identifiable {
    let id: String
    let name: String
    let minBMI: Double
    let maxBMI: Double?
    let minWeightKg: Double
    let maxWeightKg: Double?
    let color: Color
}

struct BMISummary {
    let currentBMI: Double
    let currentCategory: BMICategoryInfo
    let highestRecordedKg: Double
    let healthyMinKg: Double
    let healthyMaxKg: Double
    let categories: [BMICategoryInfo]
}

enum TrendMomentum: String {
    case accelerating
    case steady
    case slowing

    var label: String {
        switch self {
        case .accelerating: return "Accelerating"
        case .steady:       return "Steady"
        case .slowing:      return "Slowing"
        }
    }

    var icon: String {
        switch self {
        case .accelerating: return "bolt.fill"
        case .steady:       return "equal.circle.fill"
        case .slowing:      return "tortoise.fill"
        }
    }
}

struct PersonalRecords {
    let best7DayDropKg: Double?
    let best7DayDropDate: Date?
    let longestFavorableTrendDays: Int
}

struct PredictionSummary {
    let effectiveWeeklyRateKg: Double
    let rate7dKg: Double?
    let rate30dKg: Double?
    let isMovingTowardGoal: Bool
    let nextMilestoneETA: Date?
    let nextMilestoneETARange: ClosedRange<Date>?
    let finalGoalETA: Date?
    let finalGoalETARange: ClosedRange<Date>?
    let commitmentRequiredWeeklyRateKg: Double?
    let commitmentWeeksRemaining: Double?
    let commitmentDeltaVsCurrentKg: Double?
}

struct MonthlyMetrics: Identifiable {
    let id: String              // "yyyy-MM"
    let monthStart: Date
    let fullTitle: String       // "November 2026"
    let shortLabel: String      // "Nov"
    let barAxisLabel: String    // "Nov '26" or "Nov"
    let points: [TrendPoint]
    let startTrendKg: Double
    let endTrendKg: Double
    let netChangeKg: Double
    let bodyWeightPctChange: Double
    let monthLowKg: Double
    let monthHighKg: Double
    let weeklyRateKg: Double
    let daysWeighed: Int
    let totalDaysInMonth: Int
    let avgFluctuationKg: Double
}

struct TrendSummary {
    let allPoints: [TrendPoint]
    let activePoints: [TrendPoint]
    let monthlyMetrics: [MonthlyMetrics]
    let currentTrendWeightKg: Double?
    let latestRawWeightKg: Double?
    let latestEntryDate: Date?
    let effectiveStartWeightKg: Double?
    let tenDayBestKg: Double?
    let netChangeKg: Double?
    let rawNetChangeKg: Double?
    let weeklyRate7dKg: Double?
    let isWeeklyRate7dTrueWoW: Bool
    let weeklyRate14dKg: Double?
    let weeklyRate30dKg: Double?
    let weeklyRate90dKg: Double?
    let weeklyRateAllTimeKg: Double?
    let change7dKg: Double?
    let change30dKg: Double?
    let change90dKg: Double?
    let momentum: TrendMomentum?
    let personalRecords: PersonalRecords
    let isLosingGoal: Bool
    let milestones: [WeightMilestone]
    let isNewLowRecord: Bool
    let newlyAchievedMilestone: WeightMilestone?
    let predictions: PredictionSummary?
    let bmi: BMISummary?

    var nextMilestone: WeightMilestone? {
        milestones.first(where: { !$0.isCompleted })
    }

    var trendLookupByEntryId: [UUID: Double] {
        var map: [UUID: Double] = [:]
        map.reserveCapacity(allPoints.count)
        for pt in allPoints {
            map[pt.id] = pt.trendWeightKg
        }
        return map
    }
}

// MARK: - Trend Engine

enum TrendEngine {

    // MARK: Public Entry Point

    static func analyze(profile: UserProfile, explicitEntries: [WeightEntry]? = nil) -> TrendSummary {
        let sortedAll = (explicitEntries ?? profile.sortedEntriesAscending).sorted { $0.date < $1.date }
        let method = profile.smoothingMethod

        // Compute trend series across all entries.
        // If a "Start Over" baseline date is set, entries before startDate are smoothed
        // independently so historical data doesn't skew the restarted baseline.
        let allPoints: [TrendPoint]
        let activePoints: [TrendPoint]

        if let baselineDate = profile.startDate {
            let baselineDayStart = Calendar.current.startOfDay(for: baselineDate)
            let before = sortedAll.filter { $0.date < baselineDayStart }
            let after = sortedAll.filter { $0.date >= baselineDayStart }
            let beforePts = computeTrendSeries(entries: before, method: method)
            let afterPts = computeTrendSeries(entries: after, method: method)
            allPoints = attachPrior30dBaseline(to: beforePts + afterPts)
            activePoints = attachPrior30dBaseline(to: afterPts)
        } else {
            let pts = attachPrior30dBaseline(to: computeTrendSeries(entries: sortedAll, method: method))
            allPoints = pts
            activePoints = pts
        }

        guard let latest = activePoints.last ?? allPoints.last else {
            return TrendSummary(
                allPoints: allPoints,
                activePoints: activePoints,
                monthlyMetrics: [],
                currentTrendWeightKg: nil,
                latestRawWeightKg: nil,
                latestEntryDate: nil,
                effectiveStartWeightKg: profile.startWeightKg,
                tenDayBestKg: nil,
                netChangeKg: nil,
                rawNetChangeKg: nil,
                weeklyRate7dKg: nil,
                isWeeklyRate7dTrueWoW: false,
                weeklyRate14dKg: nil,
                weeklyRate30dKg: nil,
                weeklyRate90dKg: nil,
                weeklyRateAllTimeKg: nil,
                change7dKg: nil,
                change30dKg: nil,
                change90dKg: nil,
                momentum: nil,
                personalRecords: PersonalRecords(best7DayDropKg: nil, best7DayDropDate: nil, longestFavorableTrendDays: 0),
                isLosingGoal: (profile.startWeightKg ?? profile.goalWeightKg) >= profile.goalWeightKg,
                milestones: [],
                isNewLowRecord: false,
                newlyAchievedMilestone: nil,
                predictions: nil,
                bmi: nil
            )
        }

        let workingPoints = activePoints.isEmpty ? allPoints : activePoints
        let effectiveStartKg = profile.startWeightKg ?? workingPoints.first?.rawWeightKg ?? latest.rawWeightKg
        let goalKg = profile.goalWeightKg
        let isLosingGoal = goalKg <= effectiveStartKg

        let currentTrendKg = latest.trendWeightKg
        let latestRawKg = latest.rawWeightKg
        let netChangeKg = currentTrendKg - effectiveStartKg
        let rawNetChangeKg = latestRawKg - effectiveStartKg

        // 10-Day Best (min for weight loss, max for weight gain)
        let tenDaysAgo = Calendar.current.date(byAdding: .day, value: -10, to: latest.date) ?? latest.date.addingTimeInterval(-10 * 86400)
        let recent10d = workingPoints.filter { $0.date >= tenDaysAgo }
        let tenDayBestKg: Double? = isLosingGoal
            ? recent10d.map(\.rawWeightKg).min()
            : recent10d.map(\.rawWeightKg).max()

        // Multi-window rates (7d, 14d, 30d, 90d, All Time) & total changes
        let (rate7d, isTrueWoW) = computeWeeklyRate7d(points: workingPoints)
        let rate14d = computeWeeklyRate(days: 14, minFallbackDays: 3.0, points: workingPoints)
        let rate30d = computeWeeklyRate30d(points: workingPoints)
        let rate90d = computeWeeklyRate(days: 90, minFallbackDays: 21.0, points: workingPoints)
        let rateAllTime: Double? = {
            let anchorDate = profile.startDate.map { Calendar.current.startOfDay(for: $0) } ?? workingPoints.first?.date
            guard let startAnchor = anchorDate else { return nil }
            let days = latest.date.timeIntervalSince(startAnchor) / 86400.0
            guard days >= 2.0 else { return nil }
            return ((currentTrendKg - effectiveStartKg) / days) * 7.0
        }()
        let change7d = computeWindowChange(days: 7, minFallbackDays: 1.0, points: workingPoints)
        let change30d = computeWindowChange(days: 30, minFallbackDays: 2.0, points: workingPoints)
        let change90d = computeWindowChange(days: 90, minFallbackDays: 21.0, points: workingPoints)
        let momentum = computeMomentum(rate7d: rate7d, rate30d: rate30d, isLosingGoal: isLosingGoal)
        let personalRecords = computePersonalRecords(points: workingPoints, isLosingGoal: isLosingGoal)

        // Milestones (aligned with latest scale weight so new lows immediately advance progress)
        let milestones = computeMilestones(
            startKg: effectiveStartKg,
            goalKg: goalKg,
            currentWeightKg: latestRawKg,
            points: workingPoints,
            mode: profile.milestoneMode,
            count: max(1, profile.milestoneCount),
            fixedStepKg: max(0.5, profile.milestoneFixedStepKg)
        )

        // New-Low / New-Best Celebration detection
        let isNewLowRecord = detectNewBest(points: workingPoints, isLosingGoal: isLosingGoal)
        let newlyAchievedMilestone = milestones.last(where: { m in
            guard m.isCompleted, let achievedDate = m.completedDate else { return false }
            return abs(latest.date.timeIntervalSince(achievedDate)) <= 3 * 86400
        })

        // Predictions (blend 7d + 30d when both exist for a responsive yet stable current pace)
        let effectiveRate: Double? = {
            if let r7 = rate7d, let r30 = rate30d {
                return (r7 + r30) / 2.0
            }
            return rate30d ?? rate7d
        }()
        let predictions = computePredictions(
            currentTrendKg: currentTrendKg,
            goalKg: goalKg,
            nextMilestoneKg: milestones.first(where: { !$0.isCompleted })?.targetWeightKg,
            weeklyRateKg: effectiveRate,
            rate7dKg: rate7d,
            rate30dKg: rate30d,
            isLosingGoal: isLosingGoal,
            commitmentTargetDate: profile.commitmentTargetDate,
            referenceDate: latest.date
        )

        // BMI
        let highestRecordedKg = max(
            allPoints.map(\.rawWeightKg).max() ?? latestRawKg,
            effectiveStartKg,
            currentTrendKg
        )
        let bmi = computeBMI(
            currentWeightKg: currentTrendKg,
            highestRecordedKg: highestRecordedKg,
            heightCm: profile.heightCm,
            standard: profile.bmiStandard
        )

        let monthlyMetrics = computeMonthlyMetrics(from: allPoints)

        return TrendSummary(
            allPoints: allPoints,
            activePoints: activePoints,
            monthlyMetrics: monthlyMetrics,
            currentTrendWeightKg: currentTrendKg,
            latestRawWeightKg: latestRawKg,
            latestEntryDate: latest.date,
            effectiveStartWeightKg: effectiveStartKg,
            tenDayBestKg: tenDayBestKg,
            netChangeKg: netChangeKg,
            rawNetChangeKg: rawNetChangeKg,
            weeklyRate7dKg: rate7d,
            isWeeklyRate7dTrueWoW: isTrueWoW,
            weeklyRate14dKg: rate14d,
            weeklyRate30dKg: rate30d,
            weeklyRate90dKg: rate90d,
            weeklyRateAllTimeKg: rateAllTime,
            change7dKg: change7d,
            change30dKg: change30d,
            change90dKg: change90d,
            momentum: momentum,
            personalRecords: personalRecords,
            isLosingGoal: isLosingGoal,
            milestones: milestones,
            isNewLowRecord: isNewLowRecord,
            newlyAchievedMilestone: newlyAchievedMilestone,
            predictions: predictions,
            bmi: bmi
        )
    }

    // MARK: Smoothing Algorithms

    static func computeTrendSeries(entries: [WeightEntry], method: SmoothingMethod) -> [TrendPoint] {
        guard !entries.isEmpty else { return [] }

        switch method {
        case .hybrid:
            return computeHybridSmoothing(entries: entries)
        case .doubleExponential:
            return computeDoubleExponential(entries: entries)
        case .exponential:
            return computeExponential(entries: entries)
        case .sevenDayMA:
            return computeSevenDayMA(entries: entries)
        }
    }

    /// TrendScale Hybrid Smoothing:
    /// Time-aware damped Holt's linear trend filter with soft outlier damping for single-day water weight spikes.
    private static func computeHybridSmoothing(entries: [WeightEntry]) -> [TrendPoint] {
        var result: [TrendPoint] = []
        result.reserveCapacity(entries.count)

        var level = entries[0].weightKg
        var slopePerDay = 0.0
        let tauDays = 4.2
        let betaBase = 0.12
        let phi = 0.88 // trend damping factor

        result.append(TrendPoint(
            id: entries[0].id,
            date: entries[0].date,
            rawWeightKg: entries[0].weightKg,
            trendWeightKg: level,
            prior30dTrendKg: nil,
            note: entries[0].note
        ))

        for i in 1..<entries.count {
            let entry = entries[i]
            let prev = entries[i - 1]
            let dtDays = max(0.05, entry.date.timeIntervalSince(prev.date) / 86400.0)

            let dampedSlope = slopePerDay * pow(phi, min(dtDays, 14.0))
            let predicted = level + dampedSlope * min(dtDays, 10.0)
            let residual = entry.weightKg - predicted

            // Soft outlier damping: dampen sudden >1.2kg water-weight spikes smoothly
            let effectiveResidual: Double
            let spikeThreshold = 1.2
            if abs(residual) > spikeThreshold {
                let excess = abs(residual) - spikeThreshold
                effectiveResidual = (residual > 0 ? 1.0 : -1.0) * (spikeThreshold + excess * 0.45)
            } else {
                effectiveResidual = residual
            }

            let alpha = min(0.65, max(0.08, 1.0 - exp(-dtDays / tauDays)))
            let newLevel = predicted + alpha * effectiveResidual

            let instantSlope = (newLevel - level) / max(0.5, dtDays)
            let beta = min(0.25, betaBase * min(dtDays, 3.0))
            let newSlope = beta * instantSlope + (1.0 - beta) * dampedSlope

            level = newLevel
            slopePerDay = max(-0.35, min(0.35, newSlope))

            result.append(TrendPoint(
                id: entry.id,
                date: entry.date,
                rawWeightKg: entry.weightKg,
                trendWeightKg: level,
                prior30dTrendKg: nil,
                note: entry.note
            ))
        }

        return result
    }

    /// Standard Double Exponential Smoothing (Holt's linear method).
    private static func computeDoubleExponential(entries: [WeightEntry]) -> [TrendPoint] {
        var result: [TrendPoint] = []
        result.reserveCapacity(entries.count)

        let alpha = 0.22
        let beta = 0.08
        var level = entries[0].weightKg
        var trend = entries.count > 1 ? (entries[1].weightKg - entries[0].weightKg) * 0.25 : 0.0

        result.append(TrendPoint(
            id: entries[0].id,
            date: entries[0].date,
            rawWeightKg: entries[0].weightKg,
            trendWeightKg: level,
            prior30dTrendKg: nil,
            note: entries[0].note
        ))

        for i in 1..<entries.count {
            let y = entries[i].weightKg
            let prevLevel = level
            level = alpha * y + (1.0 - alpha) * (prevLevel + trend)
            trend = beta * (level - prevLevel) + (1.0 - beta) * trend

            result.append(TrendPoint(
                id: entries[i].id,
                date: entries[i].date,
                rawWeightKg: y,
                trendWeightKg: level,
                prior30dTrendKg: nil,
                note: entries[i].note
            ))
        }

        return result
    }

    /// Classic Exponential Moving Average (EMA, alpha = 0.15).
    private static func computeExponential(entries: [WeightEntry]) -> [TrendPoint] {
        var result: [TrendPoint] = []
        result.reserveCapacity(entries.count)

        let alpha = 0.15
        var smoothed = entries[0].weightKg

        for entry in entries {
            smoothed = alpha * entry.weightKg + (1.0 - alpha) * smoothed
            result.append(TrendPoint(
                id: entry.id,
                date: entry.date,
                rawWeightKg: entry.weightKg,
                trendWeightKg: smoothed,
                prior30dTrendKg: nil,
                note: entry.note
            ))
        }

        return result
    }

    /// True 7-Day Rolling Moving Average in O(N) time using a sliding window sum.
    private static func computeSevenDayMA(entries: [WeightEntry]) -> [TrendPoint] {
        var result: [TrendPoint] = []
        result.reserveCapacity(entries.count)

        let windowSeconds: TimeInterval = 7 * 86400
        var startIdx = 0
        var windowSum = 0.0

        for i in 0..<entries.count {
            let current = entries[i]
            windowSum += current.weightKg

            while startIdx < i && current.date.timeIntervalSince(entries[startIdx].date) > windowSeconds {
                windowSum -= entries[startIdx].weightKg
                startIdx += 1
            }

            let count = i - startIdx + 1
            let avg = count > 0 ? windowSum / Double(count) : current.weightKg
            result.append(TrendPoint(
                id: current.id,
                date: current.date,
                rawWeightKg: current.weightKg,
                trendWeightKg: avg,
                prior30dTrendKg: nil,
                note: current.note
            ))
        }

        return result
    }

    /// Attach interpolated trend weight from 30 days prior to each point in O(N) time via a two-pointer sweep.
    private static func attachPrior30dBaseline(to points: [TrendPoint]) -> [TrendPoint] {
        guard !points.isEmpty else { return [] }
        let thirtyDays: TimeInterval = 30 * 86400
        let firstDate = points[0].date

        var result: [TrendPoint] = []
        result.reserveCapacity(points.count)
        var leftIdx = 0

        for pt in points {
            let targetDate = pt.date.addingTimeInterval(-thirtyDays)
            let baseline: Double?

            if targetDate < firstDate {
                baseline = nil
            } else {
                while leftIdx + 1 < points.count && points[leftIdx + 1].date <= targetDate {
                    leftIdx += 1
                }
                let exact = points[leftIdx]
                if leftIdx + 1 < points.count {
                    let next = points[leftIdx + 1]
                    let span = next.date.timeIntervalSince(exact.date)
                    if span > 0 {
                        let frac = targetDate.timeIntervalSince(exact.date) / span
                        baseline = exact.trendWeightKg + frac * (next.trendWeightKg - exact.trendWeightKg)
                    } else {
                        baseline = exact.trendWeightKg
                    }
                } else {
                    baseline = points.last?.trendWeightKg
                }
            }

            result.append(TrendPoint(
                id: pt.id,
                date: pt.date,
                rawWeightKg: pt.rawWeightKg,
                trendWeightKg: pt.trendWeightKg,
                prior30dTrendKg: baseline,
                note: pt.note
            ))
        }

        return result
    }

    /// O(log N) binary-search interpolation on a date-sorted `TrendPoint` array.
    private static func interpolatedTrend(at date: Date, in points: [TrendPoint]) -> Double? {
        guard let first = points.first, date >= first.date else { return nil }
        guard let last = points.last else { return nil }
        if date >= last.date { return last.trendWeightKg }

        var low = 0
        var high = points.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if points[mid].date <= date {
                low = mid
            } else {
                high = mid - 1
            }
        }

        let exact = points[low]
        guard low + 1 < points.count else { return exact.trendWeightKg }
        let next = points[low + 1]
        let span = next.date.timeIntervalSince(exact.date)
        guard span > 0 else { return exact.trendWeightKg }
        let frac = date.timeIntervalSince(exact.date) / span
        return exact.trendWeightKg + frac * (next.trendWeightKg - exact.trendWeightKg)
    }

    // MARK: Rates (7d True WoW & 30d)

    /// True week-over-week rate: average of last 7 days vs average of prior 7 days.
    /// Falls back to trend slope over available recent window when < 14 days of history exists.
    private static func computeWeeklyRate7d(points: [TrendPoint]) -> (rateKgPerWeek: Double?, isTrueWoW: Bool) {
        guard let latest = points.last, points.count >= 2 else { return (nil, false) }

        let d7 = latest.date.addingTimeInterval(-7 * 86400)
        let d14 = latest.date.addingTimeInterval(-14 * 86400)

        let currentWeek = points.filter { $0.date > d7 && $0.date <= latest.date }
        let priorWeek = points.filter { $0.date > d14 && $0.date <= d7 }

        if !currentWeek.isEmpty && !priorWeek.isEmpty {
            let currentAvg = currentWeek.map(\.rawWeightKg).reduce(0, +) / Double(currentWeek.count)
            let priorAvg = priorWeek.map(\.rawWeightKg).reduce(0, +) / Double(priorWeek.count)
            return (currentAvg - priorAvg, true)
        }

        // Graceful fallback: trend delta over available recent points scaled to 7 days
        let reference = points.first(where: { $0.date >= d14 }) ?? points.first!
        let days = latest.date.timeIntervalSince(reference.date) / 86400.0
        guard days >= 1.0 else { return (nil, false) }
        let rate = ((latest.trendWeightKg - reference.trendWeightKg) / days) * 7.0
        return (rate, false)
    }

    private static func computeWeeklyRate30d(points: [TrendPoint]) -> Double? {
        computeWeeklyRate(days: 30, minFallbackDays: 2.0, points: points)
    }

    private static func computeWeeklyRate(days windowDays: Int, minFallbackDays: Double, points: [TrendPoint]) -> Double? {
        guard let latest = points.last, points.count >= 2 else { return nil }
        let targetDate = latest.date.addingTimeInterval(-Double(windowDays) * 86400)

        if let priorTrend = interpolatedTrend(at: targetDate, in: points) {
            return ((latest.trendWeightKg - priorTrend) / Double(windowDays)) * 7.0
        }

        guard let oldest = points.first else { return nil }
        let availableDays = latest.date.timeIntervalSince(oldest.date) / 86400.0
        guard availableDays >= minFallbackDays else { return nil }
        return ((latest.trendWeightKg - oldest.trendWeightKg) / availableDays) * 7.0
    }

    private static func computeWindowChange(days windowDays: Int, minFallbackDays: Double, points: [TrendPoint]) -> Double? {
        guard let latest = points.last, points.count >= 2 else { return nil }
        let targetDate = latest.date.addingTimeInterval(-Double(windowDays) * 86400)

        if let priorTrend = interpolatedTrend(at: targetDate, in: points) {
            return latest.trendWeightKg - priorTrend
        }

        guard let oldest = points.first else { return nil }
        let availableDays = latest.date.timeIntervalSince(oldest.date) / 86400.0
        guard availableDays >= minFallbackDays else { return nil }
        return latest.trendWeightKg - oldest.trendWeightKg
    }

    private static func computeMomentum(rate7d: Double?, rate30d: Double?, isLosingGoal: Bool) -> TrendMomentum? {
        guard let r7 = rate7d, let r30 = rate30d else { return nil }
        let prog7 = isLosingGoal ? -r7 : r7
        let prog30 = isLosingGoal ? -r30 : r30
        let diff = prog7 - prog30

        if diff >= 0.12 && prog7 > 0.05 {
            return .accelerating
        } else if diff <= -0.12 {
            return .slowing
        } else {
            return .steady
        }
    }

    private static func computePersonalRecords(points: [TrendPoint], isLosingGoal: Bool) -> PersonalRecords {
        guard points.count >= 2 else {
            return PersonalRecords(best7DayDropKg: nil, best7DayDropDate: nil, longestFavorableTrendDays: 0)
        }

        // 1. Best 7-Day Drop (or Gain if gaining goal) across rolling 7-day trend windows
        var bestDelta: Double? = nil
        var bestDate: Date? = nil

        for pt in points {
            let sevenDaysEarlier = pt.date.addingTimeInterval(-7 * 86400)
            guard let prior7d = interpolatedTrend(at: sevenDaysEarlier, in: points) else { continue }
            let delta = pt.trendWeightKg - prior7d
            let isFavorable = isLosingGoal ? delta < -0.05 : delta > 0.05
            guard isFavorable else { continue }

            if let existing = bestDelta {
                let isBetter = isLosingGoal ? (delta < existing) : (delta > existing)
                if isBetter {
                    bestDelta = delta
                    bestDate = pt.date
                }
            } else {
                bestDelta = delta
                bestDate = pt.date
            }
        }

        // 2. Longest Downward (or Favorable) Trend streak in calendar days
        var longestDays = 0
        var runStart: Date? = nil
        var runEnd: Date? = nil

        for i in 1..<points.count {
            let prev = points[i - 1]
            let curr = points[i]
            let diff = curr.trendWeightKg - prev.trendWeightKg
            let isFavorableStep = isLosingGoal ? (diff <= 0.005) : (diff >= -0.005)

            if isFavorableStep {
                if runStart == nil {
                    runStart = prev.date
                }
                runEnd = curr.date
                if let start = runStart, let end = runEnd {
                    let spanDays = Int(floor(end.timeIntervalSince(start) / 86400.0))
                    if spanDays > longestDays {
                        longestDays = spanDays
                    }
                }
            } else {
                runStart = nil
                runEnd = nil
            }
        }

        return PersonalRecords(
            best7DayDropKg: bestDelta,
            best7DayDropDate: bestDate,
            longestFavorableTrendDays: longestDays
        )
    }

    // MARK: Milestones

    private static func computeMilestones(
        startKg: Double,
        goalKg: Double,
        currentWeightKg: Double,
        points: [TrendPoint],
        mode: MilestoneMode,
        count: Int,
        fixedStepKg: Double
    ) -> [WeightMilestone] {
        let totalSpan = abs(startKg - goalKg)
        guard totalSpan >= 0.1 else { return [] }

        let direction: Double = goalKg < startKg ? -1.0 : 1.0
        let milestoneTargets: [Double]

        switch mode {
        case .equalCount:
            let n = max(1, min(30, count))
            let step = totalSpan / Double(n)
            milestoneTargets = (1...n).map { i in
                i == n ? goalKg : startKg + direction * step * Double(i)
            }
        case .fixedStep:
            let step = max(0.5, fixedStepKg)
            var targets: [Double] = []
            var cursor = startKg + direction * step
            var guardCount = 0
            while guardCount < 40 {
                if (direction < 0 && cursor <= goalKg + 0.05) || (direction > 0 && cursor >= goalKg - 0.05) {
                    targets.append(goalKg)
                    break
                }
                targets.append(cursor)
                cursor += direction * step
                guardCount += 1
            }
            if targets.isEmpty || abs((targets.last ?? 0) - goalKg) > 0.05 {
                targets.append(goalKg)
            }
            milestoneTargets = targets
        }

        var milestones: [WeightMilestone] = []
        var prevTarget = startKg
        var foundCurrent = false

        for (idx, target) in milestoneTargets.enumerated() {
            let segSpan = abs(target - prevTarget)
            let progress: Double
            if segSpan < 0.001 {
                progress = 1.0
            } else if direction < 0 {
                progress = max(0.0, min(1.0, (prevTarget - currentWeightKg) / segSpan))
            } else {
                progress = max(0.0, min(1.0, (currentWeightKg - prevTarget) / segSpan))
            }

            let isCompleted = progress >= 0.999
            let isCurrent = !isCompleted && !foundCurrent
            if isCurrent { foundCurrent = true }

            let completedDate: Date? = points.first(where: { pt in
                direction < 0 ? pt.rawWeightKg <= target : pt.rawWeightKg >= target
            })?.date

            milestones.append(WeightMilestone(
                index: idx + 1,
                totalCount: milestoneTargets.count,
                startWeightKg: prevTarget,
                targetWeightKg: target,
                progress: progress,
                isCompleted: isCompleted,
                isCurrent: isCurrent,
                completedDate: isCompleted ? completedDate : nil
            ))

            prevTarget = target
        }

        return milestones
    }

    private static func detectNewBest(points: [TrendPoint], isLosingGoal: Bool) -> Bool {
        guard points.count >= 3, let latest = points.last else { return false }
        let prior = points.dropLast()
        if isLosingGoal {
            let priorMinRaw = prior.map(\.rawWeightKg).min() ?? .infinity
            let priorMinTrend = prior.map(\.trendWeightKg).min() ?? .infinity
            return latest.rawWeightKg <= priorMinRaw || latest.trendWeightKg < priorMinTrend - 0.01
        } else {
            let priorMaxRaw = prior.map(\.rawWeightKg).max() ?? -.infinity
            let priorMaxTrend = prior.map(\.trendWeightKg).max() ?? -.infinity
            return latest.rawWeightKg >= priorMaxRaw || latest.trendWeightKg > priorMaxTrend + 0.01
        }
    }

    // MARK: Predictions

    private static func computePredictions(
        currentTrendKg: Double,
        goalKg: Double,
        nextMilestoneKg: Double?,
        weeklyRateKg: Double?,
        rate7dKg: Double?,
        rate30dKg: Double?,
        isLosingGoal: Bool,
        commitmentTargetDate: Date?,
        referenceDate: Date
    ) -> PredictionSummary {
        let rate = weeklyRateKg ?? 0.0
        let remainingToGoal = goalKg - currentTrendKg
        let isMovingTowardGoal = (remainingToGoal < 0 && rate < -0.02) || (remainingToGoal > 0 && rate > 0.02)

        func etaDate(to targetKg: Double, atWeeklyRate weeklyRate: Double) -> Date? {
            let rem = targetKg - currentTrendKg
            let movingToward = (rem < 0 && weeklyRate < -0.02) || (rem > 0 && weeklyRate > 0.02)
            guard movingToward else { return nil }
            let days = rem / (weeklyRate / 7.0)
            guard days > 0 && days < 3650 else { return nil }
            return referenceDate.addingTimeInterval(days * 86400)
        }

        func etaRange(to targetKg: Double) -> ClosedRange<Date>? {
            let candidates = [rate7dKg, rate30dKg].compactMap { r -> Date? in
                guard let r else { return nil }
                return etaDate(to: targetKg, atWeeklyRate: r)
            }
            guard candidates.count == 2 else { return nil }
            let earlier = min(candidates[0], candidates[1])
            let later = max(candidates[0], candidates[1])
            guard later.timeIntervalSince(earlier) >= 86400 else { return nil }
            return earlier...later
        }

        let nextMilestoneETA: Date? = nextMilestoneKg.flatMap { etaDate(to: $0, atWeeklyRate: rate) }
        let nextMilestoneETARange: ClosedRange<Date>? = nextMilestoneKg.flatMap { etaRange(to: $0) }
        let finalGoalETA: Date? = etaDate(to: goalKg, atWeeklyRate: rate)
        let finalGoalETARange: ClosedRange<Date>? = etaRange(to: goalKg)

        var requiredWeeklyRate: Double? = nil
        var weeksRemaining: Double? = nil
        var deltaVsCurrent: Double? = nil

        if let targetDate = commitmentTargetDate {
            let days = targetDate.timeIntervalSince(Date()) / 86400.0
            if days >= 1.0 {
                let weeks = days / 7.0
                let req = remainingToGoal / weeks
                requiredWeeklyRate = req
                weeksRemaining = weeks
                deltaVsCurrent = req - rate
            }
        }

        return PredictionSummary(
            effectiveWeeklyRateKg: rate,
            rate7dKg: rate7dKg,
            rate30dKg: rate30dKg,
            isMovingTowardGoal: isMovingTowardGoal,
            nextMilestoneETA: nextMilestoneETA,
            nextMilestoneETARange: nextMilestoneETARange,
            finalGoalETA: finalGoalETA,
            finalGoalETARange: finalGoalETARange,
            commitmentRequiredWeeklyRateKg: requiredWeeklyRate,
            commitmentWeeksRemaining: weeksRemaining,
            commitmentDeltaVsCurrentKg: deltaVsCurrent
        )
    }

    static func projectWeight(
        from currentTrendKg: Double,
        weeklyRateKg: Double,
        targetDate: Date,
        referenceDate: Date = Date()
    ) -> Double {
        let days = max(0, targetDate.timeIntervalSince(referenceDate) / 86400.0)
        return max(25.0, currentTrendKg + (weeklyRateKg / 7.0) * days)
    }

    // MARK: BMI (WHO & NHS)

    static func computeBMI(
        currentWeightKg: Double,
        highestRecordedKg: Double,
        heightCm: Double,
        standard: BMIStandard
    ) -> BMISummary {
        let heightM = max(1.0, heightCm / 100.0)
        let h2 = heightM * heightM
        let bmi = currentWeightKg / h2

        let categories: [BMICategoryInfo]
        switch standard {
        case .who:
            categories = [
                BMICategoryInfo(id: "under", name: "Underweight", minBMI: 0, maxBMI: 18.5, minWeightKg: 0, maxWeightKg: 18.5 * h2, color: Color(hex: 0x38BDF8)),
                BMICategoryInfo(id: "healthy", name: "Healthy", minBMI: 18.5, maxBMI: 25.0, minWeightKg: 18.5 * h2, maxWeightKg: 25.0 * h2, color: Color(hex: 0x22C55E)),
                BMICategoryInfo(id: "over", name: "Overweight", minBMI: 25.0, maxBMI: 30.0, minWeightKg: 25.0 * h2, maxWeightKg: 30.0 * h2, color: Color(hex: 0xF59E0B)),
                BMICategoryInfo(id: "obese1", name: "Obese Class I", minBMI: 30.0, maxBMI: 35.0, minWeightKg: 30.0 * h2, maxWeightKg: 35.0 * h2, color: Color(hex: 0xF97316)),
                BMICategoryInfo(id: "obese2", name: "Obese Class II", minBMI: 35.0, maxBMI: 40.0, minWeightKg: 35.0 * h2, maxWeightKg: 40.0 * h2, color: Color(hex: 0xEF4444)),
                BMICategoryInfo(id: "obese3", name: "Obese Class III", minBMI: 40.0, maxBMI: nil, minWeightKg: 40.0 * h2, maxWeightKg: nil, color: Color(hex: 0xB91C1C))
            ]
        case .nhs:
            categories = [
                BMICategoryInfo(id: "under", name: "Underweight", minBMI: 0, maxBMI: 18.5, minWeightKg: 0, maxWeightKg: 18.5 * h2, color: Color(hex: 0x38BDF8)),
                BMICategoryInfo(id: "healthy", name: "Healthy Weight", minBMI: 18.5, maxBMI: 25.0, minWeightKg: 18.5 * h2, maxWeightKg: 25.0 * h2, color: Color(hex: 0x22C55E)),
                BMICategoryInfo(id: "over", name: "Overweight", minBMI: 25.0, maxBMI: 30.0, minWeightKg: 25.0 * h2, maxWeightKg: 30.0 * h2, color: Color(hex: 0xF59E0B)),
                BMICategoryInfo(id: "obese", name: "Obese", minBMI: 30.0, maxBMI: 40.0, minWeightKg: 30.0 * h2, maxWeightKg: 40.0 * h2, color: Color(hex: 0xEF4444)),
                BMICategoryInfo(id: "sev_obese", name: "Severely Obese", minBMI: 40.0, maxBMI: nil, minWeightKg: 40.0 * h2, maxWeightKg: nil, color: Color(hex: 0xB91C1C))
            ]
        }

        let matched = categories.first(where: { cat in
            if let maxB = cat.maxBMI {
                return bmi >= cat.minBMI && bmi < maxB
            }
            return bmi >= cat.minBMI
        }) ?? categories.last!

        return BMISummary(
            currentBMI: bmi,
            currentCategory: matched,
            highestRecordedKg: highestRecordedKg,
            healthyMinKg: 18.5 * h2,
            healthyMaxKg: 25.0 * h2,
            categories: categories
        )
    }

    // MARK: Chart Variance Band Helper

    /// Splits points into contiguous favorable (green) / unfavorable (red) segments comparing
    /// current trend weight against the trend weight 30 days prior.
    /// Breaks segments across large logging gaps (>14d) and inserts exact crossover points
    /// so shaded bands stay clean and undistorted across 90D, 6M, 1Y, and All ranges.
    static func buildVarianceSegments(points: [TrendPoint], isLosingGoal: Bool) -> [VarianceSegmentPoint] {
        let eligible = points.compactMap { pt -> (TrendPoint, Double)? in
            guard let prior = pt.prior30dTrendKg else { return nil }
            return (pt, prior)
        }
        guard eligible.count >= 2 else { return [] }

        var segments: [VarianceSegmentPoint] = []
        var seriesId = 0
        var lastFavorable: Bool? = nil
        var prevDate: Date? = nil

        for (idx, item) in eligible.enumerated() {
            let (pt, prior) = item
            let favorable = isLosingGoal ? (pt.trendWeightKg <= prior) : (pt.trendWeightKg >= prior)

            // Break polygon across large gaps (>14 days without weigh-ins)
            if let prevD = prevDate, pt.date.timeIntervalSince(prevD) > 14 * 86400 {
                seriesId += 1
                lastFavorable = nil
            } else if let prevFav = lastFavorable, prevFav != favorable {
                // Compute exact crossing point between prev and current so red/green never overlap
                let prevItem = eligible[idx - 1]
                let d0 = prevItem.0.trendWeightKg - prevItem.1
                let d1 = pt.trendWeightKg - prior
                let denom = d0 - d1
                let t = abs(denom) > 1e-6 ? max(0.0, min(1.0, d0 / denom)) : 0.5
                let crossTime = prevItem.0.date.timeIntervalSince1970
                    + t * (pt.date.timeIntervalSince1970 - prevItem.0.date.timeIntervalSince1970)
                let crossDate = Date(timeIntervalSince1970: crossTime)
                let crossWeight = prevItem.0.trendWeightKg + t * (pt.trendWeightKg - prevItem.0.trendWeightKg)

                // Close previous segment cleanly at crossover
                segments.append(VarianceSegmentPoint(
                    id: "\(seriesId)-cross-end-\(idx)",
                    seriesId: seriesId,
                    date: crossDate,
                    trendKg: crossWeight,
                    baselineKg: crossWeight,
                    isFavorable: prevFav
                ))

                // Start new segment cleanly at crossover
                seriesId += 1
                segments.append(VarianceSegmentPoint(
                    id: "\(seriesId)-cross-start-\(idx)",
                    seriesId: seriesId,
                    date: crossDate,
                    trendKg: crossWeight,
                    baselineKg: crossWeight,
                    isFavorable: favorable
                ))
            }

            segments.append(VarianceSegmentPoint(
                id: "\(seriesId)-\(pt.id.uuidString)",
                seriesId: seriesId,
                date: pt.date,
                trendKg: pt.trendWeightKg,
                baselineKg: prior,
                isFavorable: favorable
            ))
            lastFavorable = favorable
            prevDate = pt.date
        }

        // Remove orphan single-point series that cannot form an area polygon
        let counts = Dictionary(grouping: segments, by: \.seriesId).mapValues(\.count)
        return segments.filter { (counts[$0.seriesId] ?? 0) >= 2 }
    }

    // MARK: Monthly Analytics (Single Source of Truth)

    private static let monthFullFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.dateFormat = "MMMM yyyy"
        return fmt
    }()

    private static let monthShortFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.dateFormat = "MMM"
        return fmt
    }()

    private static let monthShortYearFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.dateFormat = "MMM ''yy"
        return fmt
    }()

    static func monthStart(for date: Date) -> Date {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: date)
        return cal.date(from: comps) ?? date
    }

    static func monthKey(for date: Date) -> String {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", comps.year ?? 0, comps.month ?? 0)
    }

    /// Computes metrics for every calendar month present in `points` (sorted oldest -> newest) in O(N) time.
    static func computeMonthlyMetrics(from points: [TrendPoint]) -> [MonthlyMetrics] {
        guard !points.isEmpty else { return [] }

        let cal = Calendar.current
        var grouped: [String: (start: Date, items: [TrendPoint])] = [:]

        for pt in points {
            let key = monthKey(for: pt.date)
            if var bucket = grouped[key] {
                bucket.items.append(pt)
                grouped[key] = bucket
            } else {
                grouped[key] = (monthStart(for: pt.date), [pt])
            }
        }

        let orderedBuckets = grouped.sorted { $0.value.start < $1.value.start }
        let distinctYears = Set(orderedBuckets.map { cal.component(.year, from: $0.value.start) })
        let includeYearOnBar = distinctYears.count > 1

        var results: [MonthlyMetrics] = []
        results.reserveCapacity(orderedBuckets.count)

        var priorClosingPoint: TrendPoint? = nil

        for (key, bucket) in orderedBuckets {
            // `points` is already sorted ascending by date; items appended in order preserve sort order.
            let monthPts = bucket.items
            guard let firstPt = monthPts.first, let lastPt = monthPts.last else { continue }

            // Use the closing trend point from the previous month as the opening baseline when available
            let startTrendKg = priorClosingPoint?.trendWeightKg ?? firstPt.trendWeightKg
            let baselineDate = priorClosingPoint?.date ?? firstPt.date

            let endTrendKg = lastPt.trendWeightKg
            let netChangeKg = endTrendKg - startTrendKg
            let pctChange = startTrendKg > 0 ? (netChangeKg / startTrendKg) * 100.0 : 0.0

            var lowKg = firstPt.rawWeightKg
            var highKg = firstPt.rawWeightKg
            var sumFluct = 0.0
            var uniqueDaysSet: Set<Date> = []

            for pt in monthPts {
                if pt.rawWeightKg < lowKg { lowKg = pt.rawWeightKg }
                if pt.rawWeightKg > highKg { highKg = pt.rawWeightKg }
                sumFluct += abs(pt.deltaKg)
                uniqueDaysSet.insert(cal.startOfDay(for: pt.date))
            }

            let elapsedDays = max(1.0, lastPt.date.timeIntervalSince(baselineDate) / 86400.0)
            let weeklyRateKg = (netChangeKg / elapsedDays) * 7.0
            let totalDays = cal.range(of: .day, in: .month, for: bucket.start)?.count ?? 30
            let avgFluct = sumFluct / Double(max(1, monthPts.count))

            results.append(MonthlyMetrics(
                id: key,
                monthStart: bucket.start,
                fullTitle: monthFullFormatter.string(from: bucket.start),
                shortLabel: monthShortFormatter.string(from: bucket.start),
                barAxisLabel: includeYearOnBar
                    ? monthShortYearFormatter.string(from: bucket.start)
                    : monthShortFormatter.string(from: bucket.start),
                points: monthPts,
                startTrendKg: startTrendKg,
                endTrendKg: endTrendKg,
                netChangeKg: netChangeKg,
                bodyWeightPctChange: pctChange,
                monthLowKg: lowKg,
                monthHighKg: highKg,
                weeklyRateKg: weeklyRateKg,
                daysWeighed: uniqueDaysSet.count,
                totalDaysInMonth: totalDays,
                avgFluctuationKg: avgFluct
            ))

            priorClosingPoint = lastPt
        }

        return results
    }
}
