// Pure parsing and change detection shared by the media_stream provider and
// its test.
import Foundation

/// The players the bar shows. Browsers and video apps also publish Now Playing.
let allowedBundles: Set<String> = [
    "com.jpochyla.psst",
    "com.spotify.client",
    "com.apple.Music",
]

struct MediaTrack: Equatable {
    let playing: Bool
    let artist: String
    let title: String
    let bundle: String
    /// The cover as base64, when the line carries one.
    let artworkData: String?
}

/// What one line of `media-control stream --no-diff` means for the bar.
enum MediaUpdate: Equatable {
    case nothingPlaying
    case otherApp
    case track(MediaTrack)
}

/// Nil when the line is not a stream message.
func mediaUpdate(fromLine line: Data) -> MediaUpdate? {
    guard let message = try? JSONSerialization.jsonObject(with: line) as? [String: Any]
    else { return nil }
    guard let payload = message["payload"] as? [String: Any], !payload.isEmpty
    else { return .nothingPlaying }
    let bundle = payload["bundleIdentifier"] as? String ?? ""
    guard allowedBundles.contains(bundle) else { return .otherApp }
    let artwork = payload["artworkData"] as? String
    return .track(MediaTrack(
        playing: payload["playing"] as? Bool ?? false,
        artist: payload["artist"] as? String ?? "",
        title: payload["title"] as? String ?? "",
        bundle: bundle,
        artworkData: artwork?.isEmpty == false ? artwork : nil))
}

/// What the bar shows; `artwork` is the cover's path on disk.
struct MediaState: Equatable {
    var playing = false
    var artist = ""
    var title = ""
    var artwork = ""
    var bundle = ""

    static let stopped = MediaState()

    /// The event's fields, as items/media.lua reads them.
    var eventFields: [String] {
        ["PLAYING=" + (playing ? "true" : "false"), "ARTIST=" + artist, "TITLE=" + title,
         "ARTWORK=" + artwork, "BUNDLE=" + bundle]
    }
}

/// The state to send for `update`, or nil when the bar already shows it. The
/// stream repeats itself, and every event replays the item's label animation.
func stateToSend(_ update: MediaUpdate, artwork: String, last: MediaState?) -> MediaState? {
    switch update {
    case .nothingPlaying:
        return last == .stopped ? nil : .stopped
    case .otherApp:
        // The item is hidden while paused, so only a playing track needs hiding.
        return last?.playing == true ? .stopped : nil
    case .track(let track):
        let state = MediaState(playing: track.playing, artist: track.artist, title: track.title,
                               artwork: artwork, bundle: track.bundle)
        return state == last ? nil : state
    }
}

/// A file name that follows the cover's content (FNV-1a), so a new cover gets a
/// new path and the bar reloads the image.
func artworkName(_ base64: String) -> String {
    var hash: UInt64 = 0xcbf2_9ce4_8422_2325
    for byte in base64.utf8 {
        hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
    }
    return "cover-" + String(hash, radix: 16) + ".jpg"
}
