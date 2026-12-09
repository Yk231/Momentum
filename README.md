# Momentum

A native iOS app for bodybuilding that keeps lifting, nutrition, and progress in one place. You log your training and diet each day, follow your progress over time, and get a plan from an AI coach.

<!-- Hero screenshot -->
<p align="center">
  <img src="Screenshots/Home1.PNG" alt="Momentum Today screen" width="300">
</p>

---

## Features

### 🏠 Today
- Sunday–Saturday week strip that turns green on logged days
- Streak flame for consecutive logged days
- Cards for nutrition, training, and body weight
- Progress photos saved to the day they were taken
- Tap **Today** to open a calendar and view any day, or tap a day in the week strip to see that day's log
- Body-weight history with a trend chart

<p align="center">
  <img src="Screenshots/Home2.PNG" alt="Viewing a past day" width="250">
  <img src="Screenshots/WeighInProgress.PNG" alt="Body-weight trend and weigh-ins" width="250">
</p>

### 🏋️ Workouts
- Group your split into folders (Push/Pull/Legs, Upper/Lower, etc)
- Start a routine for any day, including past days, and log sets, reps, and weight for each movement
- Press and hold to rename routines or edit a movement's name and target sets × reps
- A progress chart for every movement:
  - Weight on the Y-axis and date on the X-axis
  - Bigger dots for more reps
  - Today's sets in red, with a filter for Set 1, 2, or 3

<p align="center">
  <img src="Screenshots/Routines.PNG" alt="Workouts tab" width="250">
  <img src="Screenshots/BenchProgress.PNG" alt="Movement progress chart" width="250">
</p>

### 🥗 Diet
- Meal logging in the style of MyFitnessPal
- Food search (USDA) and a barcode scanner (Open Food Facts) for quick tracking
- Daily calorie tracking against your goals
- Micronutrient breakdown
- Goals screen with a TDEE calculator

<p align="center">
  <img src="Screenshots/Diet.PNG" alt="Diet diary" width="200">
  <img src="Screenshots/AddToBreakfast.PNG" alt="Adding food" width="200">
  <img src="Screenshots/Nutrients.PNG" alt="Nutrient breakdown" width="200">
  <img src="Screenshots/Goals.PNG" alt="Goals and TDEE calculator" width="200">
</p>

### 💬 AI Coach
- A chat-based coach that builds lifting and diet plans for you, saved only after you confirm them
- Ask it how you are progressing, or log food in plain English
- Answers come from your own logged data, with every number computed in Swift

<p align="center">
  <img src="Screenshots/Coach.PNG" alt="AI coach suggestions" width="250">
  <img src="Screenshots/Coach1.PNG" alt="Coach drafting a workout plan" width="250">
  <img src="Screenshots/Coach2.PNG" alt="Coach proposing diet targets" width="250">
</p>

---

## Tech Stack

| Area | Technology |
|------|------------|
| Language | Swift |
| UI | SwiftUI |
| Persistence | SwiftData (on-device) |
| Progress Charts | Swift Charts |
| Progress Photos | PhotosUI |
| Barcode Scanning | VisionKit |
| Food Data | USDA FoodData Central API, Open Food Facts |
| AI Coach | Claude API (tool calling), Cloudflare Workers (API Proxy)|

---

## Getting Started

### Requirements
- Xcode 26.2 or later
- iOS 26.2 or later

### Run locally
```bash
git clone https://github.com/Yk231/momentum.git
cd momentum
open Momentum.xcodeproj
```
In Xcode, choose a simulator or a connected device and press **⌘R**.

---

## Author

**Yotam Krikov**, Computer Science at Indiana University Bloomington
[GitHub](https://github.com/Yk231)
