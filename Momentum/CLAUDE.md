# Momentum

Native iOS fitness app: workout logging, body-weight tracking with charts, progress photos,
calorie/macro counting (MyFitnessPal-style), and an AI coach grounded in the user's own data.

## Stack
- Swift 6, SwiftUI, iOS 17+
- SwiftData for persistence (offline-first; all user data lives on device)
- Swift Charts for graphs
- PhotosUI for progress photos, VisionKit `DataScannerViewController` for barcode scanning
- HealthKit (read weight, steps, workouts) — Phase 3
- Food data: USDA FoodData Central + Open Food Facts (barcode lookup)
- LLM: called ONLY through our own backend proxy (Cloudflare Worker). Never ship an API key in the app.

## Architecture rules
- Folder layout: `App/`, `Models/`, `Features/<Feature>/` (views + view model), `Services/` (networking, HealthKit, AI), `Utilities/`.
- Views use `@Query` for simple reads. Anything with business logic goes in an `@Observable` view model or a service.
- Weights are stored in **kg**, always. Convert with `WeightUnit` at the UI layer only.
- Food entries store per-serving nutrition + `servings`; totals are computed properties.
- Screen types are named `XxxScreen` (avoid clashing with SwiftUI types like `ProgressView`).
- Use async/await; no completion handlers. Mark UI-facing types `@MainActor`.
- Every new service gets at least one unit test (Swift Testing, `@Test`).
- Keep files small: one screen or one service per file.

## AI coach design (Phase 3)
- Uses LLM **tool calling**. The model requests data; Swift executes queries and returns compact JSON.
- Tools: `get_weight_trend(days)`, `get_nutrition_summary(days)`, `get_workout_history(days, exercise?)`,
  `get_goals()`, `get_current_plan()`, `log_food(items)` (always requires user confirmation before saving).
- **All arithmetic (averages, trends, rates, streaks) is computed in Swift**, never by the model.
- Plans (workout/diet) come back as structured JSON matching Swift `Codable` types and are saved, not just displayed.
- Send aggregates only — never progress photos or raw history unless the user opts in.
- Hard safety floors enforced in code: no calorie target below 1,500 (men) / 1,200 (women) kcal,
  no planned loss faster than ~1% bodyweight/week. Medical/injury questions → suggest a professional.

## Roadmap
1. **Phase 1** — Weight log + chart ✅, workout logging (exercises/sets, PRs), progress photos, Today dashboard.
2. **Phase 2** — Food log: search (USDA) ✅, barcode scan (Open Food Facts → USDA UPC fallback) ✅, recent foods ✅, daily totals vs. goals, macro rings.
3. **Phase 3** — HealthKit sync, AI coach with tool calling via backend proxy, natural-language food logging.
4. **Phase 4** — Widgets, tests, polish, TestFlight → App Store.

## Working style for AI assistants
- Make small, reviewable changes; one feature per change.
- Explain non-obvious SwiftUI/SwiftData decisions in a short comment.
- Don't add third-party dependencies without asking.

