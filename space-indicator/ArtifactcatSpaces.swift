// Artifactcat Space indicator: a tiny native menu bar item for yabai.
//
// Shows every Space as its number; the focused Space is drawn as a filled
// rounded tile, Spaces with windows as solid numbers, and empty Spaces as
// outlined (hollow) numbers. Sized to match the system menu bar icons (the
// notched menu bar is taller than NSStatusBar.thickness reports). Clicking a slot focuses that Space through yabai. Displays are
// separated by a wider gap.
//
// yabai signals send SIGUSR1 (`pkill -USR1 -x artifactcat-spaces`) on Space,
// window, app and display events; a slow poll catches anything without an
// event. yabai hears about a Space switch only when macOS announces it, 70-150
// ms late, so the helper also reads the active Space id from the window server
// (SkyLight, the private framework yabai uses; a local cached read) every 30 ms
// and redraws from its last Space list the moment it changes. The image is a template, so it follows the light
// or dark menu bar automatically.
//
// Build: swiftc -O -swift-version 5 ArtifactcatSpaces.swift -o artifactcat-spaces

import AppKit

struct SpaceInfo: Decodable, Equatable {
    let id: UInt64
    let index: Int
    let display: Int
    let windows: [Int]
    var hasFocus: Bool

    enum CodingKeys: String, CodingKey {
        case id, index, display, windows
        case hasFocus = "has-focus"
    }
}

struct YabaiClient {
    let path: String = ["/opt/homebrew/bin/yabai", "/usr/local/bin/yabai"]
        .first { FileManager.default.isExecutableFile(atPath: $0) } ?? "/opt/homebrew/bin/yabai"

    func run(_ arguments: [String]) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }

    func querySpaces() -> [SpaceInfo]? {
        guard let data = run(["-m", "query", "--spaces"]) else { return nil }
        guard let decoded = try? JSONDecoder().decode([SpaceInfo].self, from: data) else { return nil }
        return decoded.sorted { $0.index < $1.index }
    }
}

/// The window server's id of the active Space, read from SkyLight. nil if the
/// private symbols are missing (the indicator then relies on yabai signals).
struct ActiveSpaceReader {
    private typealias ConnectionFn = @convention(c) () -> Int32
    private typealias ActiveSpaceFn = @convention(c) (Int32) -> UInt64
    private let connection: Int32
    private let activeSpace: ActiveSpaceFn

    init?() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let connectionSymbol = dlsym(handle, "SLSMainConnectionID"),
              let activeSymbol = dlsym(handle, "SLSGetActiveSpace") else { return nil }
        connection = unsafeBitCast(connectionSymbol, to: ConnectionFn.self)()
        activeSpace = unsafeBitCast(activeSymbol, to: ActiveSpaceFn.self)
    }

    func read() -> UInt64 {
        activeSpace(connection)
    }
}

final class SpaceIndicator: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let yabai = YabaiClient()
    private let workQueue = DispatchQueue(label: "artifactcat.spaces.query")
    private var spaces: [SpaceInfo] = []
    private var slots: [(minX: CGFloat, maxX: CGFloat, index: Int)] = []
    private var imageWidth: CGFloat = 0
    private var refreshPending = false
    private var refreshAgain = false
    private var signalSource: DispatchSourceSignal?
    private var pollTimer: Timer?
    private let activeSpaceReader = ActiveSpaceReader()
    private var activeSpaceTimer: DispatchSourceTimer?
    private var lastActiveSpace: UInt64 = 0

    override init() {
        super.init()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp])
            button.imagePosition = .imageOnly
        }

        // SIGUSR1 from yabai signals: refresh now, and once more shortly after,
        // because some changes (a window sent to another Space) land a moment
        // after the event that announces them.
        signal(SIGUSR1, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        source.setEventHandler { [weak self] in
            self?.refresh()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self?.refresh() }
        }
        source.resume()
        signalSource = source

        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        if let reader = activeSpaceReader {
            lastActiveSpace = reader.read()
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: .now(), repeating: .milliseconds(30), leeway: .milliseconds(5))
            timer.setEventHandler { [weak self] in self?.checkActiveSpace() }
            timer.resume()
            activeSpaceTimer = timer
        }
        refresh()
    }

    /// Redraw at once when the window server switches Space, before yabai's
    /// event; the yabai query that follows confirms (or corrects) it.
    private func checkActiveSpace() {
        guard let reader = activeSpaceReader else { return }
        let active = reader.read()
        if active == lastActiveSpace || active == 0 { return }
        lastActiveSpace = active
        if spaces.contains(where: { $0.id == active }) {
            spaces = spaces.map { space in
                var space = space
                space.hasFocus = space.id == active
                return space
            }
            render()
        }
        refresh()
    }

    // MARK: Data

    func refresh() {
        // A poke that arrives mid-query must not be lost: the running query may
        // already be stale, so run one more after it.
        if refreshPending {
            refreshAgain = true
            return
        }
        refreshPending = true
        workQueue.async { [weak self] in
            guard let self = self else { return }
            let result = self.yabai.querySpaces()
            DispatchQueue.main.async {
                self.refreshPending = false
                defer {
                    if self.refreshAgain {
                        self.refreshAgain = false
                        self.refresh()
                    }
                }
                if let result = result {
                    if result != self.spaces || self.statusItem.button?.image == nil {
                        self.spaces = result
                        self.render()
                    }
                } else if !self.spaces.isEmpty || self.statusItem.button?.image == nil {
                    self.spaces = []
                    self.render()
                }
            }
        }
    }

    // MARK: Drawing

    private func render() {
        guard let button = statusItem.button else { return }

        if spaces.isEmpty {
            // yabai is not reachable: show a muted placeholder.
            button.image = nil
            button.title = "–"
            button.setAccessibilityLabel("Spaces unavailable")
            SpaceIndicator.writeState("Spaces unavailable")
            slots = []
            return
        }
        button.title = ""

        let drawing = SpaceIndicator.makeImage(spaces: spaces)
        slots = drawing.slots
        imageWidth = drawing.image.size.width
        button.image = drawing.image

        let focused = spaces.first { $0.hasFocus }?.index
        let occupied = spaces.filter { !$0.windows.isEmpty }.map { String($0.index) }.joined(separator: ", ")
        let label = "Space \(focused.map(String.init) ?? "?") of \(spaces.count); Spaces with windows: \(occupied.isEmpty ? "none" : occupied)"
        button.setAccessibilityLabel(label)
        SpaceIndicator.writeState(label)
    }

    /// The running helper records what it shows, for debugging and checks:
    /// /tmp/artifactcat-spaces-<uid>.state
    static func writeState(_ text: String) {
        let path = "/tmp/artifactcat-spaces-\(getuid()).state"
        try? (text + "\n").write(toFile: path, atomically: true, encoding: .utf8)
    }

    static let slotWidth: CGFloat = 24
    static let displayGap: CGFloat = 10
    static let tileHeight: CGFloat = 20
    static let font = NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .bold)
    /// Outline width for empty Spaces, as a percentage of the font size.
    static let outlineWidth: CGFloat = 5

    static func makeImage(spaces: [SpaceInfo]) -> (image: NSImage, slots: [(minX: CGFloat, maxX: CGFloat, index: Int)]) {
        let height = max(NSStatusBar.system.thickness, tileHeight + 2)
        var slots: [(minX: CGFloat, maxX: CGFloat, index: Int)] = []
        var x: CGFloat = 0
        for (offset, space) in spaces.enumerated() {
            if offset > 0 && space.display != spaces[offset - 1].display { x += displayGap }
            slots.append((x, x + slotWidth, space.index))
            x += slotWidth
        }
        let width = max(x, 1)

        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            guard let context = NSGraphicsContext.current else { return false }
            for (space, slot) in zip(spaces, slots) {
                let rect = NSRect(x: slot.minX, y: 0, width: slotWidth, height: height)
                var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
                if !space.hasFocus && space.windows.isEmpty {
                    // Positive stroke width draws the outline only.
                    attributes[.strokeWidth] = outlineWidth
                    attributes[.strokeColor] = NSColor.black
                }
                let text = NSAttributedString(string: "\(space.index)", attributes: attributes)
                let size = text.size()
                let textRect = NSRect(x: rect.midX - size.width / 2,
                                      y: rect.midY - size.height / 2,
                                      width: size.width, height: size.height)

                if space.hasFocus {
                    // Filled tile with the number knocked out of it.
                    let tileRect = NSRect(x: rect.minX + 1.5, y: rect.midY - tileHeight / 2,
                                          width: slotWidth - 3, height: tileHeight)
                    let tile = NSBezierPath(roundedRect: tileRect, xRadius: 5, yRadius: 5)
                    NSColor.black.setFill()
                    tile.fill()
                    context.saveGraphicsState()
                    context.compositingOperation = .destinationOut
                    text.draw(in: textRect)
                    context.restoreGraphicsState()
                } else {
                    text.draw(in: textRect)
                }
            }
            return true
        }
        image.isTemplate = true
        return (image, slots)
    }

    // MARK: Clicks

    @objc private func clicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }
        let point = sender.convert(event.locationInWindow, from: nil)
        let originX = (sender.bounds.width - imageWidth) / 2
        let x = point.x - originX
        guard let slot = slots.first(where: { x >= $0.minX && x < $0.maxX }) else { return }
        if spaces.first(where: { $0.index == slot.index })?.hasFocus == true { return }

        workQueue.async { [weak self] in
            _ = self?.yabai.run(["-m", "space", "--focus", String(slot.index)])
            DispatchQueue.main.async { self?.refresh() }
        }
    }
}

// Debug: `artifactcat-spaces --render-png out.png` draws the current Spaces at
// 4x on a light and a dark menu bar background and exits.
let arguments = CommandLine.arguments
if arguments.count == 3 && arguments[1] == "--render-png" {
    guard let spaces = YabaiClient().querySpaces(), !spaces.isEmpty else {
        FileHandle.standardError.write("yabai is not reachable\n".data(using: .utf8)!)
        exit(1)
    }
    let source = SpaceIndicator.makeImage(spaces: spaces).image
    let scale: CGFloat = 4, pad: CGFloat = 6
    let w = (source.size.width + pad * 2) * scale, h = (source.size.height + pad * 2) * scale
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w), pixelsHigh: Int(h * 2),
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    for (row, colors) in [(0, (NSColor(white: 0.12, alpha: 1), NSColor.white)), (1, (NSColor(white: 0.93, alpha: 1), NSColor.black))] {
        let y = CGFloat(row) * h
        colors.0.setFill()
        NSRect(x: 0, y: y, width: w, height: h).fill()
        // Tint the template the way the menu bar does.
        let tinted = NSImage(size: source.size, flipped: false) { rect in
            source.draw(in: rect)
            colors.1.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        tinted.draw(in: NSRect(x: pad * scale, y: y + pad * scale, width: source.size.width * scale, height: source.size.height * scale))
    }
    NSGraphicsContext.restoreGraphicsState()
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: arguments[2]))
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let indicator = SpaceIndicator()
app.run()
