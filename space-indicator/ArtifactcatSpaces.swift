// Artifactcat Space indicator: a tiny native menu bar item for yabai.
//
// Shows every Space as its number; the focused Space is drawn as a filled
// rounded tile, Spaces with windows as numbers, and empty Spaces as a round
// dot. Kept compact: 13 pt digits in 17 pt slots. Displays are separated by
// a wider gap. Clicking opens a menu that lists each Space with its apps;
// choosing one focuses that Space through yabai.
//
// yabai signals send SIGUSR1 (`pkill -USR1 -x artifactcat-spaces`) on Space,
// window, app and display events; a slow poll catches anything without an
// event. yabai hears about a Space switch only when macOS announces it, 70-150
// ms late, so the helper also reads the active Space id from the window server
// (SkyLight, the private framework yabai uses; a local cached read) every 30 ms
// and redraws from its last Space list the moment it changes. The image is a
// template, so it follows the light or dark menu bar automatically.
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

struct WindowInfo: Decodable {
    let id: Int
    let pid: Int32
    let app: String
    let space: Int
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

    func queryWindows() -> [WindowInfo] {
        guard let data = run(["-m", "query", "--windows"]) else { return [] }
        return (try? JSONDecoder().decode([WindowInfo].self, from: data)) ?? []
    }
}

/// One menu row: a Space and the apps on it, in yabai's window order, with
/// window counts.
struct SpaceSummary {
    let space: SpaceInfo
    let apps: [(name: String, pid: Int32, count: Int)]

    var appText: String {
        apps.map { $0.count > 1 ? "\($0.name) ×\($0.count)" : $0.name }.joined(separator: ", ")
    }

    static func build(spaces: [SpaceInfo], windows: [WindowInfo]) -> [SpaceSummary] {
        let byId = Dictionary(windows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return spaces.map { space in
            var apps: [(name: String, pid: Int32, count: Int)] = []
            for id in space.windows {
                guard let window = byId[id] else { continue }
                if let at = apps.firstIndex(where: { $0.name == window.app }) {
                    apps[at].count += 1
                } else {
                    apps.append((window.app, window.pid, 1))
                }
            }
            // The app with the most windows first (its icon leads the row).
            let ordered = apps.enumerated().sorted {
                $0.element.count != $1.element.count ? $0.element.count > $1.element.count : $0.offset < $1.offset
            }.map { $0.element }
            return SpaceSummary(space: space, apps: ordered)
        }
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

final class SpaceIndicator: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let yabai = YabaiClient()
    private let workQueue = DispatchQueue(label: "artifactcat.spaces.query")
    private var spaces: [SpaceInfo] = []
    private var refreshPending = false
    private var refreshAgain = false
    private var signalSource: DispatchSourceSignal?
    private var pollTimer: Timer?
    private let activeSpaceReader = ActiveSpaceReader()
    private var activeSpaceTimer: DispatchSourceTimer?
    private var lastActiveSpace: UInt64 = 0

    override init() {
        super.init()

        statusItem.button?.imagePosition = .imageOnly
        // A click opens the Spaces menu; it is rebuilt each time it opens.
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        statusItem.menu = menu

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
        let updated = withWindowServerFocus(spaces)
        if updated != spaces {
            spaces = updated
            render()
        }
        refresh()
    }

    /// yabai updates its focused Space only when macOS announces the switch,
    /// 70-150 ms late, so a query can still report the old Space after the
    /// window server has switched. The window server decides the focus; yabai
    /// supplies the Space list and windows. Falls back to yabai's focus when
    /// the active id is not one of yabai's Spaces.
    private func withWindowServerFocus(_ list: [SpaceInfo]) -> [SpaceInfo] {
        guard let active = activeSpaceReader?.read(), active != 0,
              list.contains(where: { $0.id == active }) else { return list }
        return list.map { space in
            var space = space
            space.hasFocus = space.id == active
            return space
        }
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
                if let queried = result {
                    let result = self.withWindowServerFocus(queried)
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
            return
        }
        button.title = ""

        button.image = SpaceIndicator.makeImage(spaces: spaces)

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

    static let slotWidth: CGFloat = 17
    static let displayGap: CGFloat = 8
    static let tileHeight: CGFloat = 17
    static let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .bold)
    /// Diameter of the dot drawn for an empty Space.
    static let dotSize: CGFloat = 5

    static func makeImage(spaces: [SpaceInfo]) -> NSImage {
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
                if !space.hasFocus && space.windows.isEmpty {
                    let dot = NSRect(x: rect.midX - dotSize / 2, y: rect.midY - dotSize / 2,
                                     width: dotSize, height: dotSize)
                    NSColor.black.setFill()
                    NSBezierPath(ovalIn: dot).fill()
                    continue
                }
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
                let text = NSAttributedString(string: "\(space.index)", attributes: attributes)
                let size = text.size()
                let textRect = NSRect(x: rect.midX - size.width / 2,
                                      y: rect.midY - size.height / 2,
                                      width: size.width, height: size.height)

                if space.hasFocus {
                    // Filled tile with the number knocked out of it.
                    let tileRect = NSRect(x: rect.minX + 1, y: rect.midY - tileHeight / 2,
                                          width: slotWidth - 2, height: tileHeight)
                    let tile = NSBezierPath(roundedRect: tileRect, xRadius: 4, yRadius: 4)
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
        return image
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let current = yabai.querySpaces(), !current.isEmpty else {
            let item = NSMenuItem(title: "yabai is not running", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            return
        }
        let summaries = SpaceSummary.build(spaces: withWindowServerFocus(current), windows: yabai.queryWindows())
        for (offset, summary) in summaries.enumerated() {
            if offset > 0 && summary.space.display != summaries[offset - 1].space.display {
                menu.addItem(.separator())
            }
            menu.addItem(menuItem(for: summary))
        }
    }

    private func menuItem(for summary: SpaceSummary) -> NSMenuItem {
        let item = NSMenuItem(title: "", action: #selector(focusSpace(_:)), keyEquivalent: "")
        item.target = self
        item.tag = summary.space.index
        item.state = summary.space.hasFocus ? .on : .off

        let title = NSMutableAttributedString(
            string: "\(summary.space.index)   ",
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .bold)])
        if summary.apps.isEmpty {
            title.append(NSAttributedString(string: "Empty", attributes: [
                .font: NSFont.menuFont(ofSize: 13), .foregroundColor: NSColor.secondaryLabelColor]))
        } else {
            title.append(NSAttributedString(string: summary.appText, attributes: [.font: NSFont.menuFont(ofSize: 13)]))
        }
        item.attributedTitle = title

        // The icon of the app with the most windows; a blank keeps rows aligned.
        let icon = summary.apps.first.flatMap { NSRunningApplication(processIdentifier: $0.pid)?.icon }
            ?? NSImage(size: NSSize(width: 16, height: 16))
        let sized = icon.copy() as? NSImage ?? icon
        sized.size = NSSize(width: 16, height: 16)
        item.image = sized
        return item
    }

    @objc private func focusSpace(_ sender: NSMenuItem) {
        let index = sender.tag
        workQueue.async { [weak self] in
            _ = self?.yabai.run(["-m", "space", "--focus", String(index)])
            DispatchQueue.main.async { self?.refresh() }
        }
    }
}

// yabai signals poke every process with this name; a debug run must not die
// from SIGUSR1 (the indicator handles it through a dispatch source).
signal(SIGUSR1, SIG_IGN)

// Debug: `artifactcat-spaces --print-menu` prints the menu rows and exits.
if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--print-menu" {
    let client = YabaiClient()
    guard let spaces = client.querySpaces() else { print("yabai is not running"); exit(1) }
    for summary in SpaceSummary.build(spaces: spaces, windows: client.queryWindows()) {
        let mark = summary.space.hasFocus ? "✓" : " "
        print("\(mark) \(summary.space.index)   \(summary.apps.isEmpty ? "Empty" : summary.appText)")
    }
    exit(0)
}

// Debug: `artifactcat-spaces --render-png out.png` draws the current Spaces at
// 4x on a light and a dark menu bar background and exits.
let arguments = CommandLine.arguments
if arguments.count == 3 && arguments[1] == "--render-png" {
    guard let spaces = YabaiClient().querySpaces(), !spaces.isEmpty else {
        FileHandle.standardError.write("yabai is not reachable\n".data(using: .utf8)!)
        exit(1)
    }
    let source = SpaceIndicator.makeImage(spaces: spaces)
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
