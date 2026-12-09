import Foundation
import SwiftData

// MARK: - Units & enums

/// Weights are always stored in kilograms; convert only at the UI layer.
enum WeightUnit: String, CaseIterable, Identifiable {
    case lb, kg

    var id: String { rawValue }

    private static let kgPerLb = 0.45359237

    func toKg(_ value: Double) -> Double { self == .kg ? value : value * Self.kgPerLb }
    func fromKg(_ value: Double) -> Double { self == .kg ? value : value / Self.kgPerLb }
}

enum MealType: String, CaseIterable, Codable, Identifiable {
    case breakfast, lunch, dinner, snacks
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

// MARK: - Body weight

@Model
final class WeightEntry {
    var date: Date
    var weightKg: Double
    var note: String?

    init(date: Date = .now, weightKg: Double, note: String? = nil) {
        self.date = date
        self.weightKg = weightKg
        self.note = note
    }
}

// MARK: - Training: Routine (folder) → Movement → LiftSet (logged history)

@Model
final class Routine {
    var name: String
    var symbol: String
    var order: Int
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \Movement.routine)
    var movements: [Movement] = []

    /// Days this routine was done (one session per day).
    @Relationship(deleteRule: .cascade, inverse: \WorkoutSession.routine)
    var sessions: [WorkoutSession] = []

    /// SwiftData to-many relationships are UNORDERED, so order is stored explicitly.
    var orderedMovements: [Movement] { movements.sorted { $0.order < $1.order } }

    var lastTrained: Date? { movements.flatMap(\.sets).map(\.date).max() }

    init(name: String, symbol: String = "folder.fill", order: Int) {
        self.name = name
        self.symbol = symbol
        self.order = order
        self.createdAt = .now
    }
}

@Model
final class Movement {
    var name: String
    var order: Int
    var targetSets: Int
    var targetReps: String
    var notes: String?
    var routine: Routine?

    @Relationship(deleteRule: .cascade, inverse: \LiftSet.movement)
    var sets: [LiftSet] = []

    var lastSet: LiftSet? { sets.max { $0.date < $1.date } }

    init(name: String, order: Int, targetSets: Int = 3, targetReps: String = "8–12", notes: String? = nil) {
        self.name = name
        self.order = order
        self.targetSets = targetSets
        self.targetReps = targetReps
        self.notes = notes
    }
}

@Model
final class LiftSet {
    var date: Date
    var reps: Int
    var weightKg: Double
    var rpe: Double?
    var movement: Movement?

    var sample: LiftMath.SetSample { .init(date: date, reps: reps, weightKg: weightKg) }
    var volumeKg: Double { Double(reps) * weightKg }

    init(date: Date = .now, reps: Int, weightKg: Double, rpe: Double? = nil) {
        self.date = date
        self.reps = reps
        self.weightKg = weightKg
        self.rpe = rpe
    }
}

// MARK: - Nutrition

@Model
final class FoodEntry {
    var date: Date
    var name: String
    var brand: String?
    var mealTypeRaw: String
    var servings: Double
    var servingDescription: String
    var barcode: String?

    // Nutrition PER SERVING. Use `totals` for amounts eaten.
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var fiber: Double
    var sugar: Double
    var saturatedFat: Double
    var sodiumMg: Double
    var cholesterolMg: Double
    var potassiumMg: Double

    var mealType: MealType {
        get { MealType(rawValue: mealTypeRaw) ?? .snacks }
        set { mealTypeRaw = newValue.rawValue }
    }

    var perServing: NutritionFacts {
        NutritionFacts(calories: calories, protein: protein, carbs: carbs, fat: fat,
                       fiber: fiber, sugar: sugar, saturatedFat: saturatedFat,
                       sodiumMg: sodiumMg, cholesterolMg: cholesterolMg, potassiumMg: potassiumMg)
    }

    var totals: NutritionFacts { perServing * servings }

    init(date: Date = .now, name: String, brand: String? = nil, mealType: MealType,
         servings: Double = 1, servingDescription: String = "1 serving",
         perServing: NutritionFacts, barcode: String? = nil) {
        self.date = date
        self.name = name
        self.brand = brand
        self.mealTypeRaw = mealType.rawValue
        self.servings = servings
        self.servingDescription = servingDescription
        self.barcode = barcode
        self.calories = perServing.calories
        self.protein = perServing.protein
        self.carbs = perServing.carbs
        self.fat = perServing.fat
        self.fiber = perServing.fiber
        self.sugar = perServing.sugar
        self.saturatedFat = perServing.saturatedFat
        self.sodiumMg = perServing.sodiumMg
        self.cholesterolMg = perServing.cholesterolMg
        self.potassiumMg = perServing.potassiumMg
    }
}

// MARK: - Workout sessions: a routine attached to one calendar day

@Model
final class WorkoutSession {
    /// Start of the calendar day this workout belongs to (not when it was entered),
    /// so a workout can be back-filled on a past day.
    var day: Date
    var createdAt: Date
    var routine: Routine?

    init(day: Date) {
        self.day = Calendar.current.startOfDay(for: day)
        self.createdAt = .now
    }

    /// The session for `routine` on `day`, created if needed.
    /// The relationship is set after insert: setting it inside init, before the object
    /// is in a context, is a known SwiftData pitfall.
    @discardableResult
    static func ensure(for routine: Routine, on day: Date, in context: ModelContext) -> WorkoutSession {
        let start = Calendar.current.startOfDay(for: day)
        if let existing = routine.sessions.first(where: { $0.day == start }) { return existing }
        let session = WorkoutSession(day: start)
        context.insert(session)
        session.routine = routine
        return session
    }
}

/// Timestamps for things logged "on" a day: now for today, otherwise noon that day.
/// `sequence` adds a minute per earlier item so back-filled entries keep their order.
enum DayLogging {
    static func date(on day: Date, sequence: Int = 0, calendar: Calendar = .current) -> Date {
        if calendar.isDateInToday(day) { return .now }
        return calendar.startOfDay(for: day).addingTimeInterval(12 * 3600 + Double(sequence) * 60)
    }
}

// MARK: - Progress photos

@Model
final class ProgressPhoto {
    var date: Date
    /// Stored outside the SQLite file so the database stays small.
    @Attribute(.externalStorage) var imageData: Data
    var note: String?

    init(date: Date = .now, imageData: Data, note: String? = nil) {
        self.date = date
        self.imageData = imageData
        self.note = note
    }
}

// MARK: - Goals

@Model
final class Goal {
    var targetWeightKg: Double?
    var dailyCalories: Int
    var proteinGrams: Int
    var carbsGrams: Int
    var fatGrams: Int
    var updatedAt: Date

    init(targetWeightKg: Double? = nil, dailyCalories: Int, proteinGrams: Int, carbsGrams: Int, fatGrams: Int) {
        self.targetWeightKg = targetWeightKg
        self.dailyCalories = dailyCalories
        self.proteinGrams = proteinGrams
        self.carbsGrams = carbsGrams
        self.fatGrams = fatGrams
        self.updatedAt = .now
    }
}
