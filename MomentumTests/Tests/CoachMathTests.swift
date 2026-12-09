import Testing
import Foundation
@testable import VivaLift

@MainActor
struct CoachMathTests {
    private let calendar = Calendar.current
    private let base = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_767_225_600))

    private func day(_ offset: Int, hour: Int = 8) -> Date {
        base.addingTimeInterval(Double(offset) * 86_400 + Double(hour) * 3600)
    }

    // MARK: Weight

    @Test func slopeOfPerfectLineIsExact() throws {
        // Losing 0.1 kg every day.
        let weighIns = (0..<10).map { CoachMath.WeighIn(date: day($0), kg: 80 - 0.1 * Double($0)) }
        let slope = try #require(CoachMath.slopeKgPerDay(weighIns))
        #expect(abs(slope - -0.1) < 1e-9)
    }

    @Test func slopeNeedsTwoDistinctTimes() {
        #expect(CoachMath.slopeKgPerDay([.init(date: day(0), kg: 80)]) == nil)
        #expect(CoachMath.slopeKgPerDay([.init(date: day(0), kg: 80), .init(date: day(0), kg: 81)]) == nil)
    }

    @Test func weightTrendReportsChangeAndWeeklyRate() throws {
        let weighIns = (0..<15).map { CoachMath.WeighIn(date: day($0), kg: 90 - 0.1 * Double($0)) }.shuffled()
        let trend = try #require(CoachMath.weightTrend(weighIns))
        #expect(trend.firstKg == 90)
        #expect(abs(trend.latestKg - 88.6) < 1e-9)
        #expect(abs(trend.changeKg - -1.4) < 1e-9)
        #expect(abs(try #require(trend.ratePerWeekKg) - -0.7) < 1e-9)
        // Last 7 days (days 8–14): mean of 89.2 … 88.6 = 88.9
        #expect(abs(trend.recentAverageKg - 88.9) < 1e-9)
    }

    @Test func weightTrendIsNilWithoutData() {
        #expect(CoachMath.weightTrend([]) == nil)
    }

    // MARK: Nutrition

    @Test func dailyIntakesSumEntriesPerDay() {
        let entries: [(date: Date, facts: NutritionFacts)] = [
            (day(0, hour: 8), NutritionFacts(calories: 500, protein: 30)),
            (day(0, hour: 19), NutritionFacts(calories: 700, protein: 50)),
            (day(1, hour: 12), NutritionFacts(calories: 2000, protein: 150)),
        ]
        let days = CoachMath.dailyIntakes(entries, calendar: calendar)
        #expect(days.count == 2)
        #expect(days[0].facts.calories == 1200)
        #expect(days[0].facts.protein == 80)
    }

    @Test func nutritionSummaryCountsTargetDays() throws {
        let targets = MacroTargets(calories: 2500, protein: 180, carbs: 280, fat: 75)
        let days = [
            CoachMath.DayIntake(day: day(0), facts: NutritionFacts(calories: 2400, protein: 180)), // on both
            CoachMath.DayIntake(day: day(1), facts: NutritionFacts(calories: 3200, protein: 171)), // protein only (95%)
            CoachMath.DayIntake(day: day(2), facts: NutritionFacts(calories: 2600, protein: 100)), // calories only
        ]
        let summary = try #require(CoachMath.nutritionSummary(days, targets: targets, calendar: calendar))
        #expect(summary.daysLogged == 3)
        #expect(summary.daysOnCalorieTarget == 2)
        #expect(summary.daysHitProtein == 2)
        #expect(abs(summary.average.calories - 2733.333) < 0.01)
    }

    @Test func maintenanceSubtractsWeightChangeEnergy() throws {
        // Eating 2500/day while losing 0.5 kg/week → maintenance ≈ 2500 + 0.5 × 7700 / 7 = 3050.
        let intakes = (0..<14).map { CoachMath.DayIntake(day: day($0), facts: NutritionFacts(calories: 2500)) }
        let weighIns = (0...14).map { CoachMath.WeighIn(date: day($0), kg: 85 - 0.5 / 7 * Double($0)) }
        let maintenance = try #require(CoachMath.estimatedMaintenanceCalories(intakes: intakes, weighIns: weighIns))
        #expect(abs(maintenance - 3050) < 0.5)
    }

    @Test func maintenanceNeedsTwoWeeksOfData() {
        let intakes = (0..<10).map { CoachMath.DayIntake(day: day($0), facts: NutritionFacts(calories: 2500)) }
        let weighIns = (0..<10).map { CoachMath.WeighIn(date: day($0), kg: 80) }
        #expect(CoachMath.estimatedMaintenanceCalories(intakes: intakes, weighIns: weighIns) == nil)
    }

    // MARK: Training

    @Test func trainingSummaryComparesFirstAndLatestSessionInWindow() throws {
        let sets = [
            CoachMath.LoggedSet(movement: "Bench Press", routine: "Push", date: day(0), reps: 8, kg: 80),   // before window
            CoachMath.LoggedSet(movement: "Bench Press", routine: "Push", date: day(10), reps: 8, kg: 80),
            CoachMath.LoggedSet(movement: "Bench Press", routine: "Push", date: day(10, hour: 9), reps: 6, kg: 85),
            CoachMath.LoggedSet(movement: "Bench Press", routine: "Push", date: day(17), reps: 6, kg: 90),  // PR
            CoachMath.LoggedSet(movement: "Squat", routine: "Legs", date: day(1), reps: 5, kg: 120),       // before window only
        ]
        let summary = CoachMath.trainingSummary(allSets: sets, windowStart: day(5, hour: 0), calendar: calendar)
        #expect(summary.trainingDays == 2)
        #expect(summary.movements.count == 1)

        let bench = try #require(summary.movements.first)
        #expect(bench.sessions == 2)
        #expect(bench.sets == 3)
        #expect(bench.firstSessionBest.kg == 85)
        #expect(bench.latestSessionBest.kg == 90)
        #expect(bench.personalRecords == 2) // 85×6 and 90×6 both beat 80×8's estimated 1RM
    }

    @Test func bestSetBreaksTiesWithReps() throws {
        let sets = [
            CoachMath.LoggedSet(movement: "Row", routine: nil, date: day(0), reps: 6, kg: 70),
            CoachMath.LoggedSet(movement: "Row", routine: nil, date: day(0), reps: 9, kg: 70),
        ]
        #expect(try #require(CoachMath.bestSet(sets)).reps == 9)
    }
}
