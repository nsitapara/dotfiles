// Now Playing for the bar on macOS 15.4+, where SketchyBar's own media_change
// event and nowplaying-cli no longer hear MediaRemote. `media-control stream`
// blocks until playback changes and prints one JSON line per change; each
// change the bar doesn't show yet fires one SketchyBar event:
//   <event> PLAYING=true ARTIST=… TITLE=… ARTWORK=<jpeg path> BUNDLE=…
// The bar launches one copy and `killall`s the previous one first.
//
// Usage: media_stream <event-name>
import Foundation

// SbarLua puts a 60-second alarm on exec children; this one runs forever.
alarm(0)

let args = CommandLine.arguments
guard args.count == 2 else {
    fputs("Usage: media_stream <event-name>\n", stderr)
    exit(1)
}
let event = args[1]

func findBin(_ name: String) -> String? {
    ["/opt/homebrew/bin/", "/usr/local/bin/"].map { $0 + name }
        .first { FileManager.default.isExecutableFile(atPath: $0) }
}
// Without media-control the bar keeps SketchyBar's own media_change event.
guard let mediaControl = findBin("media-control"), let sketchybar = findBin("sketchybar")
else { exit(0) }

/// True when the command ran and exited 0.
@discardableResult
func run(_ path: String, _ arguments: [String]) -> Bool {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: path)
    task.arguments = arguments
    task.standardInput = FileHandle.nullDevice
    task.standardOutput = FileHandle.nullDevice
    task.standardError = FileHandle.nullDevice
    guard (try? task.run()) != nil else { return false }
    task.waitUntilExit()
    return task.terminationStatus == 0
}

// The bar's reload stops this provider with SIGTERM. Take the stream along, or
// every reload leaves a media-control process until the next track change.
var streamPID: pid_t = 0
let signalSources = [SIGTERM, SIGINT, SIGHUP].map { number -> DispatchSourceSignal in
    signal(number, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
    source.setEventHandler {
        if streamPID > 0 { kill(streamPID, SIGTERM) }
        exit(0)
    }
    source.resume()
    return source
}

// Covers are kept as bar-sized JPEGs; start without the ones an earlier run left.
let coverDirectory = NSTemporaryDirectory() + "sketchybar-media-artwork"
try? FileManager.default.removeItem(atPath: coverDirectory)
var coverPath = ""

/// Writes the cover and points `coverPath` at it. A cover that can't be
/// written leaves the previous one showing.
func saveCover(_ base64: String) {
    let path = coverDirectory + "/" + artworkName(base64)
    if path == coverPath { return }
    guard let image = Data(base64Encoded: base64, options: .ignoreUnknownCharacters) else { return }
    // Made here, not once at start: macOS clears idle temporary folders.
    try? FileManager.default.createDirectory(atPath: coverDirectory, withIntermediateDirectories: true)
    let original = path + ".original"
    guard FileManager.default.createFile(atPath: original, contents: image) else { return }
    defer { try? FileManager.default.removeItem(atPath: original) }
    // sips rather than ImageIO here: decoding in this process would keep the
    // image frameworks loaded for good.
    guard run("/usr/bin/sips", ["-s", "format", "jpeg", "-z", "56", "56", original, "--out", path])
    else { return }
    if !coverPath.isEmpty { try? FileManager.default.removeItem(atPath: coverPath) }
    coverPath = path
}

var lastSent: MediaState?

func handle(_ line: Data) {
    guard let update = mediaUpdate(fromLine: line) else { return }
    if case .track(let track) = update, let artwork = track.artworkData { saveCover(artwork) }
    guard let state = stateToSend(update, artwork: coverPath, last: lastSent) else { return }
    lastSent = state
    run(sketchybar, ["--trigger", event] + state.eventFields)
}

while true {
    let stream = Process()
    let output = Pipe()
    stream.executableURL = URL(fileURLWithPath: mediaControl)
    stream.arguments = ["stream", "--no-diff"]
    stream.standardInput = FileHandle.nullDevice
    stream.standardOutput = output
    stream.standardError = FileHandle.nullDevice
    if (try? stream.run()) != nil {
        streamPID = stream.processIdentifier
        // A line carries the whole cover, a few hundred kilobytes.
        let lines = fdopen(dup(output.fileHandleForReading.fileDescriptor), "r")
        var buffer: UnsafeMutablePointer<CChar>?
        var capacity = 0
        while true {
            let length = getline(&buffer, &capacity, lines)
            guard length > 0, let buffer else { break }
            autoreleasepool {
                handle(Data(bytesNoCopy: buffer, count: length, deallocator: .none))
            }
        }
        free(buffer)
        fclose(lines)
        stream.waitUntilExit()
        streamPID = 0
    }
    // media-control stopped or is missing; try again shortly.
    sleep(2)
}
