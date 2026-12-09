import Foundation

enum FoodConfig {
    /// USDA FoodData Central key. `DEMO_KEY` works out of the box but allows only ~30 requests
    /// an hour per IP. A free personal key (1,000/hour) takes a minute at https://api.data.gov/signup/.
    /// Unlike the LLM key this is a free, rate-limited public-data key, so shipping it in the app
    /// is acceptable; move it behind the Worker if you ever hit abuse.
    static let usdaAPIKey = "nRwFHjkmdLF9KKzRtDkt66N9DFHNfwTHg6kwW99L"
    
    /// Open Food Facts asks every app to identify itself with a descriptive User-Agent.
    static let userAgent = "Momentum/1.0 (iOS; https://github.com/Yk231)"

    static let searchPageSize = 25
}
