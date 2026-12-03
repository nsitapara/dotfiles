// Parsing and formatting of the ai_usage SketchyBar provider.
// swiftc sketchybar/.config/sketchybar/helpers/event_providers/ai_usage/usage_format.swift \
//   tests/test_ai_usage.swift -o /tmp/test-ai-usage && /tmp/test-ai-usage
import Foundation

@main
struct AIUsageTests {
    static func main() {
        let hour = 3600.0
        let cases: [([UsageWindow], String?)] = [
            // Claude: no active 5-hour session, weekly window only.
            ([UsageWindow(used: nil, seconds: 5 * hour), UsageWindow(used: 82, seconds: week)], "82%"),
            // The 5-hour window is tighter: show it unmarked.
            ([UsageWindow(used: 40, seconds: 5 * hour), UsageWindow(used: 12, seconds: week)], "40%"),
            // The weekly one of two windows is tighter: mark it.
            ([UsageWindow(used: 4, seconds: 5 * hour), UsageWindow(used: 82.4, seconds: week)], "W 82%"),
            // Codex: a single weekly primary window is not marked.
            ([UsageWindow(used: 6, seconds: week), UsageWindow(used: nil, seconds: nil)], "6%"),
            // A tie shows the primary window.
            ([UsageWindow(used: 30, seconds: 5 * hour), UsageWindow(used: 30, seconds: week)], "30%"),
            ([UsageWindow(used: 99.6, seconds: 5 * hour)], "100%"),
            ([UsageWindow(used: nil, seconds: week)], nil),
            ([], nil),
        ]
        for (index, (windows, expected)) in cases.enumerated() {
            precondition(formatUsage(windows) == expected, "case \(index): \(String(describing: formatUsage(windows)))")
        }
        // `agy usage --json`, trimmed: Gemini (weekly bucket listed first) and
        // the "Claude and GPT models" group, which the card ignores.
        func agy(gemini weekly: Double, _ fiveHour: Double) -> [String: Any] {
            let json = """
            {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[
              {"name":"Gemini Models","buckets":[
                {"id":"gemini-weekly","window":"weekly","remaining_fraction":\(weekly)},
                {"id":"gemini-5h","window":"5h","remaining_fraction":\(fiveHour)}]},
              {"name":"Claude and GPT models","buckets":[
                {"id":"3p-weekly","window":"weekly","remaining_fraction":0},
                {"id":"3p-5h","window":"5h","remaining_fraction":0}]}]}}}
            """
            return try! JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
        }
        let antigravityCases: [([String: Any], String?)] = [
            // 5-hour limit hit: it is the tighter one, shown unmarked.
            (agy(gemini: 0.7493429780006409, 0), "100%"),
            // Weekly is tighter than the 5-hour window: marked.
            (agy(gemini: 0.4, 0.9), "W 60%"),
            (agy(gemini: 1, 1), "0%"),
            (["status": "SUCCESS"], nil),
        ]
        for (index, (response, expected)) in antigravityCases.enumerated() {
            let text = formatUsage(antigravityWindows(response))
            precondition(text == expected, "antigravity case \(index): \(String(describing: text))")
        }
        print("ai_usage formatting checks passed")
    }
}
