import Foundation

enum Sex: String, CaseIterable, Identifiable {
    case male, female
    var id: Self { self }
    var label: String { rawValue.capitalized }
}

enum ActivityLevel: String, CaseIterable, Identifiable {
    case sedentary, light, moderate, active, veryActive
    var id: Self { self }

    var multiplier: Double {
        switch self {
        case .sedentary:  return 1.2
        case .light:      return 1.375
        case .moderate:   return 1.55
        case .active:     return 1.725
        case .veryActive: return 1.9
        }
    }

    var label: String {
        switch self {
        case .sedentary:  return "Sedentary"
        case .light:      return "Lightly active"
        case .moderate:   return "Moderately active"
        case .active:     return "Very active"
        case .veryActive: return "Extremely active"
        }
    }
}

struct TDEECalculator {
    /// Uses Katch-McArdle if body fat > 0, otherwise Mifflin-St Jeor.
    static func bmr(weightLb: Double, heightIn: Double, age: Double,
                    sex: Sex, bodyFatPercent: Double) -> Double? {
        guard weightLb > 0 else { return nil }
        let kg = weightLb * 0.45359237

        if bodyFatPercent > 0 {
            guard bodyFatPercent < 70 else { return nil }
            let leanMass = kg * (1 - bodyFatPercent / 100)
            return 370 + 21.6 * leanMass
        }

        guard heightIn > 0, age > 0 else { return nil }
        let cm = heightIn * 2.54
        return 10 * kg + 6.25 * cm - 5 * age + (sex == .male ? 5 : -161)
    }

    static func tdee(weightLb: Double, heightIn: Double, age: Double, sex: Sex,
                     bodyFatPercent: Double, activity: ActivityLevel) -> Double? {
        bmr(weightLb: weightLb, heightIn: heightIn, age: age,
            sex: sex, bodyFatPercent: bodyFatPercent)
            .map { $0 * activity.multiplier }
    }
}
