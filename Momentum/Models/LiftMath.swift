import Foundation

/// Pure strength-training math. No SwiftData/SwiftUI, so it's fully unit-testable.
enum LiftMath {
    struct SetSample: Equatable {
        let date: Date
        let reps: Int
        let weightKg: Double
    }

    struct DailySummary: Identifiable, Equatable {
        let day: Date
        let topWeightKg: Double
        let estimatedOneRepMaxKg: Double
        let volumeKg: Double
        var id: Date { day }
    }

    /// Epley formula: weight × (1 + reps / 30). A single rep is its own max.
    static func estimatedOneRepMax(weightKg: Double, reps: Int) -> Double {
        guard reps > 0, weightKg > 0 else { return 0 }
        if reps == 1 { return weightKg }
        return weightKg * (1 + Double(reps) / 30)
    }

    /// One summary per calendar day, oldest first — the data behind each movement's chart.
    static func dailySummaries(_ samples: [SetSample], calendar: Calendar = .current) -> [DailySummary] {
        Dictionary(grouping: samples) { calendar.startOfDay(for: $0.date) }
            .map { day, sets in
                DailySummary(
                    day: day,
                    topWeightKg: sets.map(\.weightKg).max() ?? 0,
                    estimatedOneRepMaxKg: sets.map { estimatedOneRepMax(weightKg: $0.weightKg, reps: $0.reps) }.max() ?? 0,
                    volumeKg: sets.reduce(0) { $0 + Double($1.reps) * $1.weightKg }
                )
            }
            .sorted { $0.day < $1.day }
    }

    /// Indices (into `samples`) of sets whose estimated 1RM beat every earlier set.
    /// The very first set ever logged is not counted as a PR.
    static func personalRecordIndices(in samples: [SetSample]) -> Set<Int> {
        var best = 0.0
        var seenAny = false
        var result = Set<Int>()

        for (index, sample) in samples.enumerated().sorted(by: { $0.element.date < $1.element.date }) {
            let e1rm = estimatedOneRepMax(weightKg: sample.weightKg, reps: sample.reps)
            if seenAny && e1rm > best { result.insert(index) }
            best = max(best, e1rm)
            seenAny = true
        }
        return result
    }
}

enum LiftMetric: String, CaseIterable, Identifiable {
    case estimatedOneRepMax, topWeight, volume

    var id: String { rawValue }

    var title: String {
        switch self {
        case .estimatedOneRepMax: "Est. 1RM"
        case .topWeight: "Top set"
        case .volume: "Volume"
        }
    }

    func valueKg(_ summary: LiftMath.DailySummary) -> Double {
        switch self {
        case .estimatedOneRepMax: summary.estimatedOneRepMaxKg
        case .topWeight: summary.topWeightKg
        case .volume: summary.volumeKg
        }
    }
}
