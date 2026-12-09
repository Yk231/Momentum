import SwiftUI
import SwiftData

@main
struct VivaLiftApp: App {
    var body: some Scene {
        WindowGroup {
            RootTabView()
        }
        .modelContainer(for: AppSchema.models)
    }
}

enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        WeightEntry.self,
        Routine.self,
        Movement.self,
        LiftSet.self,
        WorkoutSession.self,
        FoodEntry.self,
        ProgressPhoto.self,
        Goal.self,
    ]
}
