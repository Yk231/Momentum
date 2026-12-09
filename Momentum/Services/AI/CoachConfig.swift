import Foundation

/// Where the coach sends requests. See Backend/coach-proxy/README.md to deploy the Worker.
enum CoachConfig {
    
    static let proxyURL = URL(string: "https://vivalift-coach.yotamkrikov.workers.dev/v1/coach")!
    static let appToken = "4985fe2c062c69d753a9342c3062e26e83ee37fdbc000b6e"

    static var isConfigured: Bool {
        !proxyURL.absoluteString.contains("YOUR-SUBDOMAIN") && appToken != "CHANGE-ME"
    }
}
