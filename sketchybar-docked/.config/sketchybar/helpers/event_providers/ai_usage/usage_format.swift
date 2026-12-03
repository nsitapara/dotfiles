// Pure parsing and formatting shared by the ai_usage provider and its test.
import Foundation

let week: Double = 7 * 24 * 3600

struct UsageWindow {
    let used: Double?
    let seconds: Double?
}

/// The tightest limit as "82%", marked "W 82%" when it is the weekly one of
/// two windows (how CodexBar labels it). Nil when no window has a reading.
func formatUsage(_ windows: [UsageWindow]) -> String? {
    let readings = windows.compactMap { window in
        window.used.map { (used: $0, seconds: window.seconds) }
    }
    // max(by:) keeps the first of equal readings, so a tie shows the primary one.
    guard let shown = readings.indices.max(by: { readings[$0].used < readings[$1].used })
    else { return nil }
    let named = readings.count > 1 && shown != 0 && readings[shown].seconds == week
    return (named ? "W " : "") + String(Int(readings[shown].used.rounded())) + "%"
}

/// The Gemini group's windows from `agy usage --json`, 5-hour first so
/// formatUsage treats it as the primary one (agy lists the weekly bucket first).
func antigravityWindows(_ response: [String: Any]) -> [UsageWindow] {
    let data = (response["command"] as? [String: Any])?["data"] as? [String: Any]
    let groups = data?["groups"] as? [[String: Any]] ?? []
    guard let gemini = groups.first(where: { ($0["name"] as? String)?.hasPrefix("Gemini") == true }),
          let buckets = gemini["buckets"] as? [[String: Any]] else { return [] }
    return [("5h", 5 * 3600.0), ("weekly", week)].map { window, seconds in
        let bucket = buckets.first { $0["window"] as? String == window }
        let remaining = (bucket?["remaining_fraction"] as? NSNumber)?.doubleValue
        return UsageWindow(used: remaining.map { (1 - $0) * 100 }, seconds: seconds)
    }
}
