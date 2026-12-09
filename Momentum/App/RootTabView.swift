import SwiftUI
import SwiftData

enum AppTab: Hashable {
    case home, workouts, diet, chat
}





struct RootTabView: View {
    @State private var selectedTab: AppTab = .home
    @State private var selectedDate = Date.now.startOfDay
    @State private var showCalendar = false

    /// Tapping "Today" while already on Home opens the calendar.
    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { selectedTab },
            set: { newTab in
                if newTab == .home && selectedTab == .home { showCalendar = true }
                selectedTab = newTab
            }
        )
    }

    var body: some View {
        TabView(selection: tabSelection) {
            HomeScreen(selectedTab: $selectedTab,
                       selectedDate: $selectedDate,
                       showCalendar: $showCalendar)
                .tabItem { Label("Today", systemImage: "calendar") }
                .tag(AppTab.home)

            WorkoutsScreen(day: $selectedDate)
                .tabItem { Label("Workouts", systemImage: "dumbbell") }
                .tag(AppTab.workouts)

            DietScreen(day: $selectedDate)
                .tabItem { Label("Diet", systemImage: "fork.knife") }
                .tag(AppTab.diet)

            ChatScreen()
                .tabItem { Label("Chat", systemImage: "bubble.left.and.text.bubble.right") }
                .tag(AppTab.chat)
        }
        .tint(.green)
    }
}
