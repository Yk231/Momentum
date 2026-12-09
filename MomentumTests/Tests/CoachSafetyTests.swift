import Testing
import Foundation
@testable import VivaLift

@MainActor
struct CoachSafetyTests {
    private typealias Targets = CoachSafety.DietTargets

    @Test func floorDependsOnSex() {
        #expect(CoachSafety.calorieFloor(for: .female) == 1200)
        #expect(CoachSafety.calorieFloor(for: .male) == 1500)
        #expect(CoachSafety.calorieFloor(for: .unspecified) == 1500)
    }

    @Test func reasonableTargetsPassUnchanged() {
        let proposed = Targets(calories: 2600, protein: 180, carbs: 300, fat: 75) // 2595 kcal from macros
        let result = CoachSafety.adjust(proposed, sex: .male, bodyweightKg: 80, maintenanceCalories: 2900)
        #expect(result == proposed)
    }

    @Test func caloriesBelowFloorAreRaised() {
        let result = CoachSafety.adjust(Targets(calories: 1000, protein: 150, carbs: 40, fat: 30),
                                        sex: .female, bodyweightKg: nil, maintenanceCalories: nil)
        #expect(result.calories == 1200)
        #expect(!result.notes.isEmpty)
    }

    @Test func deficitIsCappedAtOnePercentPerWeek() {
        // 80 kg → max 0.8 kg/week → 0.8 × 7700 / 7 = 880 kcal/day below a 2800 maintenance → 1920.
        let result = CoachSafety.adjust(Targets(calories: 1600, protein: 180, carbs: 100, fat: 50),
                                        sex: .male, bodyweightKg: 80, maintenanceCalories: 2800)
        #expect(result.calories == 1920)
        #expect(result.notes.contains { $0.contains("1%") })
    }

    @Test func macrosAreRebalancedToMatchCalories() {
        // After raising to 1500, protein 150 g (600) + fat 50 g (450) leaves 450 kcal → 112.5 g carbs.
        let result = CoachSafety.adjust(Targets(calories: 1300, protein: 150, carbs: 60, fat: 50),
                                        sex: .male, bodyweightKg: nil, maintenanceCalories: nil)
        #expect(result.calories == 1500)
        #expect(result.carbs == 113) // 112.5 rounds up
        #expect(result.protein == 150)
        #expect(result.fat == 50)
    }

    @Test func fatIsReducedWhenProteinAndFatExceedCalories() {
        let result = CoachSafety.adjust(Targets(calories: 1500, protein: 250, carbs: 0, fat: 100),
                                        sex: .male, bodyweightKg: nil, maintenanceCalories: nil)
        #expect(result.carbs == 0)
        #expect(result.fat == 56) // (1500 − 1000) / 9 ≈ 55.6
    }
}
