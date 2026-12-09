import Testing
import Foundation
@testable import VivaLift

struct LiftMathTests {
    private let base = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_767_225_600))

    private func sample(day: Int, minute: Int = 0, reps: Int, kg: Double) -> LiftMath.SetSample {
        let date = base.addingTimeInterval(Double(day) * 86_400 + Double(minute) * 60 + 12 * 3600)
        return .init(date: date, reps: reps, weightKg: kg)
    }

    @Test func epleyMatchesKnownValue() {
        // 100 kg × 10 reps → 100 × (1 + 10/30) ≈ 133.3
        #expect(abs(LiftMath.estimatedOneRepMax(weightKg: 100, reps: 10) - 133.333) < 0.01)
    }

    @Test func singleRepIsItsOwnMax() {
        #expect(LiftMath.estimatedOneRepMax(weightKg: 140, reps: 1) == 140)
    }

    @Test func zeroRepsOrWeightGivesZero() {
        #expect(LiftMath.estimatedOneRepMax(weightKg: 0, reps: 10) == 0)
        #expect(LiftMath.estimatedOneRepMax(weightKg: 100, reps: 0) == 0)
    }

    @Test func dailySummariesGroupByDayOldestFirst() {
        let samples = [
            sample(day: 1, reps: 5, kg: 100),
            sample(day: 0, reps: 8, kg: 80),
            sample(day: 1, minute: 5, reps: 3, kg: 110),
        ]
        let summaries = LiftMath.dailySummaries(samples)
        #expect(summaries.count == 2)
        #expect(summaries[0].topWeightKg == 80)
        #expect(summaries[1].topWeightKg == 110)
        #expect(summaries[1].volumeKg == 5 * 100 + 3 * 110)
    }

    @Test func firstSetIsNotAPR() {
        #expect(LiftMath.personalRecordIndices(in: [sample(day: 0, reps: 5, kg: 100)]).isEmpty)
    }

    @Test func prOnlyWhenEstimatedMaxImproves() {
        let samples = [
            sample(day: 0, reps: 5, kg: 100),  // baseline
            sample(day: 1, reps: 5, kg: 100),  // tie → not a PR
            sample(day: 2, reps: 6, kg: 100),  // more reps → PR
            sample(day: 3, reps: 3, kg: 100),  // weaker → not a PR
        ]
        #expect(LiftMath.personalRecordIndices(in: samples) == [2])
    }

    @Test func prDetectionIgnoresInputOrder() {
        let samples = [
            sample(day: 2, reps: 5, kg: 110), // index 0, latest and heaviest → PR
            sample(day: 0, reps: 5, kg: 100), // index 1, first ever
        ]
        #expect(LiftMath.personalRecordIndices(in: samples) == [0])
    }
}
