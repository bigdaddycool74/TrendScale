import Foundation

// MARK: - Smoothing Method

enum SmoothingMethod: String, CaseIterable, Identifiable, Codable {
    case hybrid = "hybrid"
    case doubleExponential = "doubleExponential"
    case exponential = "exponential"
    case sevenDayMA = "sevenDayMA"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .hybrid: return "TrendScale Hybrid Smoothing"
        case .doubleExponential: return "Double Exponential"
        case .exponential: return "Exponential (EMA)"
        case .sevenDayMA: return "7-Day Moving Average"
        }
    }

    var shortName: String {
        switch self {
        case .hybrid: return "Hybrid"
        case .doubleExponential: return "Double Exp"
        case .exponential: return "EMA"
        case .sevenDayMA: return "7-Day MA"
        }
    }

    var description: String {
        switch self {
        case .hybrid:
            return "Adaptive time-aware double exponential filter with water-weight spike damping. Best balance of smoothness and responsiveness."
        case .doubleExponential:
            return "Holt's linear trend model tracking both smoothed level and velocity."
        case .exponential:
            return "Classic exponentially weighted moving average (15% alpha) emphasizing recent weigh-ins."
        case .sevenDayMA:
            return "Simple rolling average of all weigh-ins recorded within each 7-day window."
        }
    }
}

// MARK: - Milestone Mode

enum MilestoneMode: String, CaseIterable, Identifiable, Codable {
    case equalCount = "equalCount"
    case fixedStep = "fixedStep"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .equalCount: return "Equal Milestones"
        case .fixedStep: return "Fixed Weight Steps"
        }
    }
}

// MARK: - BMI Standard

enum BMIStandard: String, CaseIterable, Identifiable, Codable {
    case who = "who"
    case nhs = "nhs"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .who: return "WHO"
        case .nhs: return "NHS"
        }
    }

    var fullTitle: String {
        switch self {
        case .who: return "WHO Standard"
        case .nhs: return "NHS Standard"
        }
    }
}

// MARK: - Chart Timeframe

enum ChartTimeframe: String, CaseIterable, Identifiable {
    case d14 = "14D"
    case d30 = "30D"
    case d90 = "90D"
    case m6 = "6M"
    case y1 = "1Y"
    case all = "All"
    case monthly = "Monthly"

    var id: String { rawValue }

    var days: Int? {
        switch self {
        case .d14: return 14
        case .d30: return 30
        case .d90: return 90
        case .m6: return 180
        case .y1: return 365
        case .all, .monthly: return nil
        }
    }
}
