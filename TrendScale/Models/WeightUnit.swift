import Foundation

// MARK: - Weight Unit

enum WeightUnit: String, CaseIterable, Identifiable, Codable {
    case kg = "kg"
    case lbs = "lbs"
    case st = "st"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .kg: return "kg"
        case .lbs: return "lbs"
        case .st: return "st"
        }
    }

    var displayName: String {
        switch self {
        case .kg: return "Kilograms (kg)"
        case .lbs: return "Pounds (lbs)"
        case .st: return "Stones & Pounds (st)"
        }
    }

    static let lbsPerKg: Double = 2.20462262185
    static let lbsPerStone: Double = 14.0

    /// Convert a canonical kilogram weight into a single scalar value in this unit (total kg, total lbs, or total stones).
    func fromKg(_ kg: Double) -> Double {
        switch self {
        case .kg: return kg
        case .lbs: return kg * Self.lbsPerKg
        case .st: return (kg * Self.lbsPerKg) / Self.lbsPerStone
        }
    }

    /// Convert a scalar value in this unit back to canonical kilograms.
    func toKg(_ value: Double) -> Double {
        switch self {
        case .kg: return value
        case .lbs: return value / Self.lbsPerKg
        case .st: return (value * Self.lbsPerStone) / Self.lbsPerKg
        }
    }

    /// Convert a stones + pounds pair into kilograms.
    static func stonesAndPoundsToKg(stones: Int, pounds: Double) -> Double {
        let totalLbs = Double(stones) * lbsPerStone + pounds
        return totalLbs / lbsPerKg
    }

    /// Split kilograms into whole stones and remaining pounds (0..<14).
    static func kgToStonesAndPounds(_ kg: Double) -> (stones: Int, pounds: Double) {
        let totalLbs = abs(kg) * lbsPerKg
        let stones = Int(floor(totalLbs / lbsPerStone))
        let remLbs = totalLbs - Double(stones) * lbsPerStone
        return (kg < 0 ? -stones : stones, remLbs)
    }

    /// Formatted weight string (e.g., "81.4 kg", "179.5 lbs", "12st 11.5lb").
    func format(_ kg: Double, includeUnit: Bool = true, decimals: Int = 1) -> String {
        switch self {
        case .kg:
            let fmt = String(format: "%.\(decimals)f", kg)
            return includeUnit ? "\(fmt) kg" : fmt
        case .lbs:
            let fmt = String(format: "%.\(decimals)f", kg * Self.lbsPerKg)
            return includeUnit ? "\(fmt) lbs" : fmt
        case .st:
            let (stones, remLbs) = Self.kgToStonesAndPounds(kg)
            let roundedLbs = (remLbs * 10).rounded() / 10
            if roundedLbs >= 14.0 {
                let adjStones = stones + (kg < 0 ? -1 : 1)
                return includeUnit ? "\(adjStones)st 0.0lb" : "\(adjStones)st 0.0"
            }
            let lbStr = String(format: "%.\(decimals)f", roundedLbs)
            return includeUnit ? "\(stones)st \(lbStr)lb" : "\(stones)st \(lbStr)"
        }
    }

    /// Formatted signed delta string (e.g., "-0.6 kg", "+1.2 lbs", "-2.4 lb").
    func formatDelta(_ deltaKg: Double, includeUnit: Bool = true, decimals: Int = 2) -> String {
        let sign = deltaKg > 0.0005 ? "+" : (deltaKg < -0.0005 ? "-" : "")
        let absKg = abs(deltaKg)
        switch self {
        case .kg:
            let fmt = String(format: "%.\(decimals)f", absKg)
            return includeUnit ? "\(sign)\(fmt) kg" : "\(sign)\(fmt)"
        case .lbs:
            let fmt = String(format: "%.\(decimals)f", absKg * Self.lbsPerKg)
            return includeUnit ? "\(sign)\(fmt) lbs" : "\(sign)\(fmt)"
        case .st:
            // Deltas in stones mode are clearest in lbs when < 14 lb, otherwise st+lb
            let totalLbs = absKg * Self.lbsPerKg
            if totalLbs < Self.lbsPerStone {
                let fmt = String(format: "%.\(decimals)f", totalLbs)
                return includeUnit ? "\(sign)\(fmt) lb" : "\(sign)\(fmt)"
            } else {
                let st = Int(floor(totalLbs / Self.lbsPerStone))
                let rem = totalLbs - Double(st) * Self.lbsPerStone
                let fmt = String(format: "%.1f", rem)
                return includeUnit ? "\(sign)\(st)st \(fmt)lb" : "\(sign)\(st)st \(fmt)"
            }
        }
    }

    /// Formatted weekly rate string (e.g., "-0.54 kg/wk", "-1.19 lbs/wk").
    func formatRatePerWeek(_ kgPerWeek: Double) -> String {
        let sign = kgPerWeek > 0.005 ? "+" : (kgPerWeek < -0.005 ? "-" : "")
        let absVal: Double
        let unitLabel: String
        switch self {
        case .kg:
            absVal = abs(kgPerWeek)
            unitLabel = "kg/wk"
        case .lbs, .st:
            absVal = abs(kgPerWeek) * Self.lbsPerKg
            unitLabel = "lbs/wk"
        }
        return String(format: "%@%.2f %@", sign, absVal, unitLabel)
    }

    /// Chart axis numeric value (kg for kg, lbs for lbs/st so continuous plotting is smooth).
    func chartValue(fromKg kg: Double) -> Double {
        switch self {
        case .kg: return kg
        case .lbs: return kg * Self.lbsPerKg
        case .st: return (kg * Self.lbsPerKg) / Self.lbsPerStone
        }
    }

    var chartAxisLabel: String {
        switch self {
        case .kg: return "kg"
        case .lbs: return "lbs"
        case .st: return "st"
        }
    }
}
