// Parsing and change detection of the media_stream SketchyBar provider.
// swiftc sketchybar/.config/sketchybar/helpers/event_providers/media_stream/media_state.swift \
//   tests/test_media_stream.swift -o /tmp/test-media-stream && /tmp/test-media-stream
import Foundation

@main
struct MediaStreamTests {
    static func main() {
        func track(_ playing: Bool, _ artist: String, _ title: String,
                   _ bundle: String = "com.jpochyla.psst", art: String? = nil) -> MediaUpdate {
            .track(MediaTrack(playing: playing, artist: artist, title: title, bundle: bundle, artworkData: art))
        }

        // One line of `media-control stream --no-diff` -> what it means for the bar.
        let lines: [(String, MediaUpdate?)] = [
            (#"{"type":"data","diff":false,"payload":{"bundleIdentifier":"com.jpochyla.psst","playing":true,"artist":"Gregory Porter","title":"I Fall In Love Too Easily","artworkData":"QUJD","duration":467.5}}"#,
             track(true, "Gregory Porter", "I Fall In Love Too Easily", art: "QUJD")),
            // Paused, and no artwork yet.
            (#"{"type":"data","diff":false,"payload":{"bundleIdentifier":"com.spotify.client","playing":false,"artist":"A","title":"B"}}"#,
             track(false, "A", "B", "com.spotify.client")),
            // Missing fields read as empty, not as a parse failure.
            (#"{"type":"data","diff":false,"payload":{"bundleIdentifier":"com.apple.Music"}}"#,
             track(false, "", "", "com.apple.Music")),
            // Text outside ASCII survives.
            (#"{"payload":{"bundleIdentifier":"com.jpochyla.psst","playing":true,"artist":"Beyoncé","title":"Don’t"}}"#,
             track(true, "Beyoncé", "Don’t")),
            // A player the bar doesn't show.
            (#"{"type":"data","diff":false,"payload":{"bundleIdentifier":"com.google.Chrome","playing":true,"title":"A video"}}"#,
             .otherApp),
            // Nothing is playing anywhere.
            (#"{"type":"data","diff":false,"payload":{}}"#, .nothingPlaying),
            (#"{"type":"data","diff":false}"#, .nothingPlaying),
            // Not a stream message.
            ("not json", nil),
            ("[1, 2]", nil),
            ("", nil),
        ]
        for (index, (line, expected)) in lines.enumerated() {
            let update = mediaUpdate(fromLine: Data(line.utf8))
            precondition(update == expected, "line \(index): \(String(describing: update))")
        }

        // An update, the cover on disk and the state last sent -> the state to
        // send, or nil when the bar already shows it.
        let playing = MediaState(playing: true, artist: "A", title: "B", artwork: "/t/1.jpg", bundle: "com.jpochyla.psst")
        let paused = MediaState(playing: false, artist: "A", title: "B", artwork: "/t/1.jpg", bundle: "com.jpochyla.psst")
        let states: [(MediaUpdate, String, MediaState?, MediaState?)] = [
            // The first track after start is always sent.
            (track(true, "A", "B"), "/t/1.jpg", nil, playing),
            // The same line again (the stream repeats itself) sends nothing.
            (track(true, "A", "B"), "/t/1.jpg", playing, nil),
            (track(false, "A", "B"), "/t/1.jpg", playing, paused),
            // Same track, its cover arrived.
            (track(true, "A", "B"), "/t/2.jpg", playing,
             MediaState(playing: true, artist: "A", title: "B", artwork: "/t/2.jpg", bundle: "com.jpochyla.psst")),
            (track(true, "A", "C"), "/t/1.jpg", playing,
             MediaState(playing: true, artist: "A", title: "C", artwork: "/t/1.jpg", bundle: "com.jpochyla.psst")),
            // Another app takes over Now Playing: hide the item once.
            (.otherApp, "/t/1.jpg", playing, .stopped),
            (.otherApp, "/t/1.jpg", paused, nil),
            (.otherApp, "/t/1.jpg", .stopped, nil),
            (.otherApp, "", nil, nil),
            // Nothing playing: hide the item, once.
            (.nothingPlaying, "/t/1.jpg", playing, .stopped),
            (.nothingPlaying, "/t/1.jpg", paused, .stopped),
            (.nothingPlaying, "", nil, .stopped),
            (.nothingPlaying, "", .stopped, nil),
        ]
        for (index, (update, artwork, last, expected)) in states.enumerated() {
            let state = stateToSend(update, artwork: artwork, last: last)
            precondition(state == expected, "state \(index): \(String(describing: state))")
        }

        // What `sketchybar --trigger` receives; items/media.lua reads these names.
        precondition(playing.eventFields == [
            "PLAYING=true", "ARTIST=A", "TITLE=B", "ARTWORK=/t/1.jpg", "BUNDLE=com.jpochyla.psst",
        ])
        precondition(MediaState.stopped.eventFields == [
            "PLAYING=false", "ARTIST=", "TITLE=", "ARTWORK=", "BUNDLE=",
        ])

        // A cover's file name follows its content, so a new cover gets a new path.
        precondition(artworkName("QUJD") == artworkName("QUJD"))
        precondition(artworkName("QUJD") != artworkName("QUJE"))
        precondition(artworkName("QUJD").hasPrefix("cover-") && artworkName("QUJD").hasSuffix(".jpg"))
        print("media_stream tests passed")
    }
}
