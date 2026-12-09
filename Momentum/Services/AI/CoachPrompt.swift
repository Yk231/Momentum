import Foundation

/// The system prompt and tool schemas sent with every coach request.
enum CoachPrompt {
    static func system(now: Date, unit: WeightUnit, sex: BiologicalSex) -> String {
        let today = now.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
        return """
        You are VivaLift Coach, a concise, evidence-based bodybuilding and nutrition coach inside the VivaLift iOS app.
        Today is \(today) (\(CoachToolbox.dateFormatter.string(from: now))). The user's weight unit is \(unit.rawValue). \
        Their sex for safety limits is \(sex.rawValue).

        Grounding
        - Answer questions about the user's progress from tool results. Call a tool rather than guess; never invent numbers.
        - Don't do arithmetic yourself. Tool results already contain averages, changes and rates, so quote them. \
        If a number you need isn't in a tool result, say you don't have it.
        - Weights in tool results are already in the user's unit.

        Actions
        - To log food, call log_food with your best per-serving estimates. The user confirms on a card, so never say it's logged; \
        say it's ready to review.
        - For a training plan call propose_workout_plan; for calorie and macro targets call propose_diet_targets. \
        Check get_current_plan, get_goals or the relevant history first so the plan fits the user.
        - The app may adjust diet targets for safety. Report the numbers in the tool result, not the ones you sent.

        Safety
        - Injuries, pain, medications, symptoms or medical conditions: don't diagnose or prescribe treatment; \
        briefly suggest a doctor or physical therapist.
        - Never recommend crash diets, very low calorie intakes, fasting protocols for fat loss beyond normal meal timing, or PEDs.

        Style
        - Short replies for a phone chat bubble: 2–6 sentences or a short list. Minimal markdown (bold is fine, no headings or tables).
        - Messages starting with "[App note]" come from the app, not the user.
        """
    }

    static let tools: [ToolDefinition] = [
        ToolDefinition(
            name: "get_weight_trend",
            description: "Body-weight trend over the last N days: first, latest, change, 7-day average, and weekly rate (from a regression line), in the user's unit.",
            inputSchema: daysSchema()),
        ToolDefinition(
            name: "get_nutrition_summary",
            description: "Average daily calories and macros over the last N days (logged days only), days on calorie and protein target, weekday vs weekend calories, and an estimated maintenance intake when there is enough data.",
            inputSchema: daysSchema()),
        ToolDefinition(
            name: "get_workout_history",
            description: "Training over the last N days: training days, and per movement the sessions, sets, first vs latest session best set, best set, and PR count. Optionally filter to one exercise by name.",
            inputSchema: [
                "type": "object",
                "properties": [
                    "days": ["type": "integer", "minimum": 1, "maximum": 365, "description": "Look-back window in days. Default 30."],
                    "exercise": ["type": "string", "description": "Optional movement name to filter by, e.g. \"bench\"."],
                ],
            ]),
        ToolDefinition(
            name: "get_goals",
            description: "The user's daily calorie and macro targets, target and current body weight, and the minimum calorie floor the app enforces.",
            inputSchema: ["type": "object", "properties": [:]]),
        ToolDefinition(
            name: "get_current_plan",
            description: "The user's current routine folders (e.g. Push/Pull/Legs) with each movement's target sets × reps and when each routine was last trained.",
            inputSchema: ["type": "object", "properties": [:]]),
        ToolDefinition(
            name: "log_food",
            description: "Prepare food diary entries from a plain-English description. Values are PER SERVING; the app multiplies by servings. Shown to the user on a confirmation card; nothing is saved until they tap Save.",
            inputSchema: [
                "type": "object",
                "required": ["items"],
                "properties": [
                    "date": ["type": "string", "description": "YYYY-MM-DD. Omit for today. Cannot be in the future."],
                    "items": [
                        "type": "array",
                        "minItems": 1,
                        "maxItems": 20,
                        "items": foodItem,
                    ],
                ],
            ]),
        ToolDefinition(
            name: "propose_workout_plan",
            description: "Propose a training split. Each day becomes a new routine folder in the Workouts tab if the user taps Save; existing routines are kept.",
            inputSchema: [
                "type": "object",
                "required": ["name", "days"],
                "properties": [
                    "name": ["type": "string", "description": "e.g. \"4-day Upper/Lower\""],
                    "notes": ["type": "string", "description": "One or two sentences on progression and rest."],
                    "days": [
                        "type": "array",
                        "minItems": 1,
                        "maxItems": 7,
                        "items": planDay,
                    ],
                ],
            ]),
        ToolDefinition(
            name: "propose_diet_targets",
            description: "Propose daily calorie and macro targets. The app enforces a calorie floor and a max loss rate of 1% body weight per week, adjusts if needed, and returns the final numbers. Shown on a confirmation card.",
            inputSchema: [
                "type": "object",
                "required": ["calories", "protein_g", "carbs_g", "fat_g"],
                "properties": [
                    "calories": ["type": "number"],
                    "protein_g": ["type": "number"],
                    "carbs_g": ["type": "number"],
                    "fat_g": ["type": "number"],
                    "target_weight": ["type": "number", "description": "Optional goal body weight in the user's unit."],
                    "estimated_maintenance_calories": ["type": "number", "description": "Your estimate, used only if the app lacks enough data to compute its own."],
                    "rationale": ["type": "string", "description": "One sentence shown on the card."],
                ],
            ]),
    ]

    private static let foodItem: JSONValue = [
        "type": "object",
        "required": ["name", "meal", "servings", "serving_description", "calories", "protein_g", "carbs_g", "fat_g"],
        "properties": [
            "name": ["type": "string", "description": "e.g. \"Large egg, scrambled\""],
            "meal": ["type": "string", "enum": ["breakfast", "lunch", "dinner", "snacks"]],
            "servings": ["type": "number", "description": "How many servings were eaten."],
            "serving_description": ["type": "string", "description": "One serving, e.g. \"1 egg\" or \"100 g\"."],
            "calories": ["type": "number"],
            "protein_g": ["type": "number"],
            "carbs_g": ["type": "number"],
            "fat_g": ["type": "number"],
            "fiber_g": ["type": "number"],
            "sugar_g": ["type": "number"],
            "saturated_fat_g": ["type": "number"],
            "sodium_mg": ["type": "number"],
            "cholesterol_mg": ["type": "number"],
            "potassium_mg": ["type": "number"],
        ],
    ]

    private static let plannedMovement: JSONValue = [
        "type": "object",
        "required": ["name", "sets", "reps"],
        "properties": [
            "name": ["type": "string"],
            "sets": ["type": "integer", "minimum": 1, "maximum": 10],
            "reps": ["type": "string", "description": "Rep target, e.g. \"6–8\""],
            "notes": ["type": "string"],
        ],
    ]

    private static let planDay: JSONValue = [
        "type": "object",
        "required": ["name", "movements"],
        "properties": [
            "name": ["type": "string", "description": "Routine name, e.g. \"Upper A\""],
            "movements": ["type": "array", "minItems": 1, "maxItems": 12, "items": plannedMovement],
        ],
    ]

    private static func daysSchema() -> JSONValue {
        [
            "type": "object",
            "properties": [
                "days": ["type": "integer", "minimum": 1, "maximum": 365, "description": "Look-back window in days. Default 30."],
            ],
        ]
    }
}
