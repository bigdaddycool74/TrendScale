import Foundation
import SwiftUI

enum AchievementCategory: String, CaseIterable, Identifiable {
    case weightLoss = "Weight Loss Milestones"
    case consistency = "Consistency Streaks"
    case trendAndGoal = "Trend & Goal Badges"

    var id: String { rawValue }
}

struct AchievementBadge: Identifiable {
    let id: String
    let category: AchievementCategory
    let title: String
    let subtitle: String
    let icon: String
    let tintColor: Color
    let isUnlocked: Bool
    let unlockedDate: Date?
    let progress: Double // 0.0...1.0
    let lockedProgressText: String
}

struct AchievementSummary {
    let badges: [AchievementBadge]
    let currentStreakDays: Int
    let longestStreakDays: Int
    let totalEntries: Int

    var unlockedCount: Int {
        badges.filter(\.isUnlocked).count
    }

    var totalCount: Int {
        badges.count
    }
}

/// Dynamically evaluates real weight loss, logging streak, and trend/goal badges
/// from the user's SwiftData weight history.
enum AchievementEngine {

    static func evaluate(
        profile: UserProfile,
        summary: TrendSummary,
        entries: [WeightEntry]
    ) -> AchievementSummary {
        let unit = profile.weightUnit
        let accent = profile.accentTheme.primaryColor
        let sortedEntries = entries.sorted { $0.date < $1.date }
        let points = summary.activePoints.isEmpty ? summary.allPoints : summary.activePoints
        let startKg = summary.effectiveStartWeightKg ?? points.first?.rawWeightKg ?? profile.goalWeightKg
        let goalKg = profile.goalWeightKg
        let isLosing = summary.isLosingGoal

        // MARK: 1. Weight Loss Milestones (1, 5, 10, 15, 20 kg)
        let milestoneKgTargets: [(Double, String, String, Color)] = [
            (1.0,  "First 1 kg Lost",  "flame.fill",             Color(hex: 0x38BDF8)),
            (5.0,  "First 5 kg Lost",  "star.fill",              Color(hex: 0x22C55E)),
            (10.0, "First 10 kg Lost", "medal.fill",             Color(hex: 0xF59E0B)),
            (15.0, "First 15 kg Lost", "crown.fill",             Color(hex: 0xA855F7)),
            (20.0, "First 20 kg Lost", "trophy.fill",            Color(hex: 0xFB7185))
        ]

        // Best loss achieved (using trend weight or scale low vs baseline start)
        let bestLossKg: Double = {
            guard !points.isEmpty else { return 0.0 }
            let bestPoint = points.map { max(startKg - $0.trendWeightKg, startKg - $0.rawWeightKg) }.max() ?? 0.0
            return max(0.0, bestPoint)
        }()

        var badges: [AchievementBadge] = []

        for (targetKg, title, icon, tint) in milestoneKgTargets {
            let unlockPt = points.first(where: { (startKg - $0.trendWeightKg) >= targetKg || (startKg - $0.rawWeightKg) >= targetKg })
            let unlocked = unlockPt != nil
            let progress = min(1.0, bestLossKg / targetKg)
            let remaining = max(0.0, targetKg - bestLossKg)
            let targetLabel = unit == .kg ? "\(Int(targetKg)) kg" : unit.format(targetKg, includeUnit: true, decimals: 0)

            badges.append(AchievementBadge(
                id: "loss_\(Int(targetKg))",
                category: .weightLoss,
                title: title,
                subtitle: "Lose \(targetLabel) from start",
                icon: icon,
                tintColor: tint,
                isUnlocked: unlocked,
                unlockedDate: unlockPt?.date,
                progress: unlocked ? 1.0 : progress,
                lockedProgressText: "\(unit.format(remaining, includeUnit: true, decimals: 1)) more to unlock"
            ))
        }

        // MARK: 2. Consistency Streaks (7-Day, 30-Day, 100 Total Weigh-Ins)
        let streakStats = computeDailyStreaks(entries: sortedEntries)

        let streak7Unlocked = streakStats.day7UnlockDate != nil
        badges.append(AchievementBadge(
            id: "streak_7",
            category: .consistency,
            title: "7-Day Logging Streak",
            subtitle: "Weigh in 7 consecutive days",
            icon: "calendar.badge.checkmark",
            tintColor: Color(hex: 0x06B6D4),
            isUnlocked: streak7Unlocked,
            unlockedDate: streakStats.day7UnlockDate,
            progress: streak7Unlocked ? 1.0 : min(1.0, Double(streakStats.longest) / 7.0),
            lockedProgressText: "\(max(1, 7 - streakStats.longest)) more day(s) to unlock"
        ))

        let streak30Unlocked = streakStats.day30UnlockDate != nil
        badges.append(AchievementBadge(
            id: "streak_30",
            category: .consistency,
            title: "30-Day Logging Streak",
            subtitle: "Weigh in 30 consecutive days",
            icon: "bolt.shield.fill",
            tintColor: Color(hex: 0xF97316),
            isUnlocked: streak30Unlocked,
            unlockedDate: streakStats.day30UnlockDate,
            progress: streak30Unlocked ? 1.0 : min(1.0, Double(streakStats.longest) / 30.0),
            lockedProgressText: "\(max(1, 30 - streakStats.longest)) more day(s) to unlock"
        ))

        let count100Unlocked = sortedEntries.count >= 100
        let count100Date = count100Unlocked ? sortedEntries[99].date : nil
        badges.append(AchievementBadge(
            id: "count_100",
            category: .consistency,
            title: "100 Total Weigh-Ins",
            subtitle: "Log 100 weight entries",
            icon: "list.number",
            tintColor: Color(hex: 0x10B981),
            isUnlocked: count100Unlocked,
            unlockedDate: count100Date,
            progress: count100Unlocked ? 1.0 : min(1.0, Double(sortedEntries.count) / 100.0),
            lockedProgressText: "\(max(1, 100 - sortedEntries.count)) more weigh-ins to unlock"
        ))

        // MARK: 3. Trend & Goal Badges
        // 3a. First Milestone Reached
        let firstM = summary.milestones.first
        let firstMUnlocked = firstM?.isCompleted ?? false
        let firstMProgress = firstM?.progress ?? 0.0
        let firstMRemKg: Double = {
            guard let m = firstM, let curr = summary.currentTrendWeightKg else { return 0 }
            return max(0, abs(curr - m.targetWeightKg))
        }()
        badges.append(AchievementBadge(
            id: "first_milestone",
            category: .trendAndGoal,
            title: "First Milestone Reached",
            subtitle: "Complete Milestone #1",
            icon: "flag.checkered",
            tintColor: accent,
            isUnlocked: firstMUnlocked,
            unlockedDate: firstM?.completedDate,
            progress: firstMUnlocked ? 1.0 : firstMProgress,
            lockedProgressText: firstM == nil
                ? "Set a goal in Settings"
                : "\(unit.format(firstMRemKg, includeUnit: true, decimals: 1)) more to unlock"
        ))

        // 3b. Halfway to Goal & 3c. Goal Weight Achieved
        let totalSpan = abs(startKg - goalKg)
        let halfwayTargetKg = startKg + (goalKg - startKg) * 0.5
        let halfwayPt = totalSpan >= 0.2 ? points.first(where: { isLosing ? $0.trendWeightKg <= halfwayTargetKg : $0.trendWeightKg >= halfwayTargetKg }) : nil
        let goalPt = totalSpan >= 0.2 ? points.first(where: { isLosing ? $0.trendWeightKg <= goalKg : $0.trendWeightKg >= goalKg }) : nil

        let currentProgressRatio: Double = {
            guard totalSpan >= 0.2, let curr = summary.currentTrendWeightKg else { return 0 }
            let moved = isLosing ? (startKg - curr) : (curr - startKg)
            return max(0.0, min(1.0, moved / totalSpan))
        }()

        let halfwayRemKg: Double = {
            guard let curr = summary.currentTrendWeightKg else { return totalSpan * 0.5 }
            return max(0, isLosing ? (curr - halfwayTargetKg) : (halfwayTargetKg - curr))
        }()
        badges.append(AchievementBadge(
            id: "halfway_goal",
            category: .trendAndGoal,
            title: "Halfway to Goal",
            subtitle: "Reach 50% of your total goal",
            icon: "chart.line.downtrend.xyaxis",
            tintColor: Color(hex: 0x8B5CF6),
            isUnlocked: halfwayPt != nil,
            unlockedDate: halfwayPt?.date,
            progress: halfwayPt != nil ? 1.0 : min(1.0, currentProgressRatio / 0.5),
            lockedProgressText: totalSpan < 0.2
                ? "Set a goal in Settings"
                : "\(unit.format(halfwayRemKg, includeUnit: true, decimals: 1)) more to unlock"
        ))

        let goalRemKg: Double = {
            guard let curr = summary.currentTrendWeightKg else { return totalSpan }
            return max(0, isLosing ? (curr - goalKg) : (goalKg - curr))
        }()
        badges.append(AchievementBadge(
            id: "goal_achieved",
            category: .trendAndGoal,
            title: "Goal Weight Achieved",
            subtitle: "Trend reaches \(unit.format(goalKg))",
            icon: "checkmark.seal.fill",
            tintColor: Color(hex: 0x22C55E),
            isUnlocked: goalPt != nil,
            unlockedDate: goalPt?.date,
            progress: goalPt != nil ? 1.0 : currentProgressRatio,
            lockedProgressText: totalSpan < 0.2
                ? "Set a goal in Settings"
                : "\(unit.format(goalRemKg, includeUnit: true, decimals: 1)) more to unlock"
        ))

        // 3d. 4-Week Downward Trend (4 consecutive weeks of favorable trend movement)
        let weeklyStreak = computeFourWeekTrendBadge(points: points, isLosing: isLosing)
        badges.append(AchievementBadge(
            id: "four_week_trend",
            category: .trendAndGoal,
            title: isLosing ? "4-Week Downward Trend" : "4-Week Steady Trend",
            subtitle: "4 consecutive favorable trend weeks",
            icon: "sparkles",
            tintColor: Color(hex: 0xF59E0B),
            isUnlocked: weeklyStreak.unlockedDate != nil,
            unlockedDate: weeklyStreak.unlockedDate,
            progress: weeklyStreak.unlockedDate != nil ? 1.0 : min(1.0, Double(weeklyStreak.bestWeeks) / 4.0),
            lockedProgressText: "\(max(1, 4 - weeklyStreak.bestWeeks)) more week(s) to unlock"
        ))

        return AchievementSummary(
            badges: badges,
            currentStreakDays: streakStats.current,
            longestStreakDays: streakStats.longest,
            totalEntries: sortedEntries.count
        )
    }

    // MARK: - Helpers

    private static func computeDailyStreaks(entries: [WeightEntry]) -> (current: Int, longest: Int, day7UnlockDate: Date?, day30UnlockDate: Date?) {
        guard !entries.isEmpty else { return (0, 0, nil, nil) }
        let cal = Calendar.current
        let uniqueDays = Array(Set(entries.map { cal.startOfDay(for: $0.date) })).sorted()

        var longest = 1
        var run = 1
        var day7Date: Date? = nil
        var day30Date: Date? = nil

        for i in 1..<uniqueDays.count {
            let diff = cal.dateComponents([.day], from: uniqueDays[i - 1], to: uniqueDays[i]).day ?? 0
            if diff == 1 {
                run += 1
            } else {
                run = 1
            }
            if run > longest { longest = run }
            if run == 7 && day7Date == nil { day7Date = uniqueDays[i] }
            if run == 30 && day30Date == nil { day30Date = uniqueDays[i] }
        }

        // Current active streak (must include today or yesterday)
        let today = cal.startOfDay(for: Date())
        var current = 0
        if let lastDay = uniqueDays.last {
            let gapFromToday = cal.dateComponents([.day], from: lastDay, to: today).day ?? 99
            if gapFromToday <= 1 {
                current = 1
                var idx = uniqueDays.count - 1
                while idx > 0 {
                    let diff = cal.dateComponents([.day], from: uniqueDays[idx - 1], to: uniqueDays[idx]).day ?? 0
                    if diff == 1 {
                        current += 1
                        idx -= 1
                    } else {
                        break
                    }
                }
            }
        }

        return (current, longest, day7Date, day30Date)
    }

    private static func computeFourWeekTrendBadge(points: [TrendPoint], isLosing: Bool) -> (bestWeeks: Int, unlockedDate: Date?) {
        guard points.count >= 4 else { return (0, nil) }
        let cal = Calendar.current

        struct WeekBucket {
            let start: Date
            let end: Date
            let avgTrend: Double
        }

        var grouped: [Date: [TrendPoint]] = [:]
        for pt in points {
            let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: pt.date)
            let wkStart = cal.date(from: comps) ?? cal.startOfDay(for: pt.date)
            grouped[wkStart, default: []].append(pt)
        }

        let weeks = grouped.keys.sorted().compactMap { start -> WeekBucket? in
            guard let items = grouped[start], !items.isEmpty else { return nil }
            let avg = items.map(\.trendWeightKg).reduce(0, +) / Double(items.count)
            return WeekBucket(start: start, end: items.last!.date, avgTrend: avg)
        }

        guard weeks.count >= 2 else { return (0, nil) }
        var run = 0
        var best = 0
        var unlockedDate: Date? = nil

        for i in 1..<weeks.count {
            let favorable = isLosing
                ? (weeks[i].avgTrend < weeks[i - 1].avgTrend - 0.02)
                : (weeks[i].avgTrend > weeks[i - 1].avgTrend + 0.02)
            if favorable {
                run += 1
                if run > best { best = run }
                if run >= 4 && unlockedDate == nil {
                    unlockedDate = weeks[i].end
                }
            } else {
                run = 0
            }
        }

        return (best, unlockedDate)
    }
}
