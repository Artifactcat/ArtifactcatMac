// Artifactcat Chess.com draw helper.
//
// While the frontmost browser window shows a Chess.com tab (its title contains
// "Chess.com"), physical Caps Lock acts as the right mouse button for drawing
// on the board:
//
//   hold Caps, move the pointer, release Caps  -> right-button drag (arrow)
//   tap Caps without moving                    -> right click (highlight)
//   press any key or click while Caps is held  -> nothing is drawn; the Hyper
//                                                 chord works as usual
//
// Karabiner turns Caps Lock into Hyper (Control + Option + Command), so "Caps
// held" is seen here as those three modifiers held together. The posted mouse
// events carry no modifier flags, so Chess.com draws its default arrow color.
// Nothing changes outside Chess.com tabs, and typing in chat is untouched
// because Caps never types.
//
// Built and started by scripts/install-chess-draw.sh. Needs the System & App
// Protection Override permission (Accessibility before macOS 27) for its event
// tap and for reading the browser's window title. Set
// ARTIFACTCAT_CHESS_DEBUG=1 in the LaunchAgent to log decisions to stderr.

import AppKit
import ApplicationServices

// MARK: - Configuration

let browserBundleIDs: Set<String> = [
  "com.google.Chrome",
  "com.google.Chrome.beta",
  "com.google.Chrome.canary",
  "com.brave.Browser",
  "com.apple.Safari",
  "org.mozilla.firefox",
  "company.thebrowser.Browser",
  "com.microsoft.edgemac",
]
let titleNeedle = "chess.com"
let hyperFlags: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand]
// Pointer travel (points) before a held Caps starts a drag, so a slight drift
// while reaching for a Hyper chord does not draw anything.
let dragThreshold: CGFloat = 8
// Timeout (seconds) for Accessibility calls made from the event tap.
let axTimeout: Float = 0.15
// Marks events this helper posts so its own tap lets them through untouched.
let postedMarker: Int64 = 0x4152_4354_4344  // "ARCTCD"

// MARK: - Logging

let debug = ProcessInfo.processInfo.environment["ARTIFACTCAT_CHESS_DEBUG"] == "1"

func log(_ message: @autoclosure () -> String) {
  guard debug else { return }
  FileHandle.standardError.write(Data("artifactcat-chess-draw: \(message())\n".utf8))
}

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data("artifactcat-chess-draw: \(message)\n".utf8))
  exit(1)  // launchd restarts the helper after its ThrottleInterval
}

// MARK: - Chess.com detection

/// True when the frontmost app is a known browser whose focused window shows
/// a Chess.com tab. The frontmost app comes from NSWorkspace: the system-wide
/// Accessibility "focused application" query fails on macOS 27 (-25204).
func chessComIsFront() -> Bool {
  guard let front = NSWorkspace.shared.frontmostApplication,
    let bundleID = front.bundleIdentifier, browserBundleIDs.contains(bundleID)
  else {
    log("front app is not a browser")
    return false
  }
  let app = AXUIElementCreateApplication(front.processIdentifier)
  AXUIElementSetMessagingTimeout(app, axTimeout)
  guard
    let window = axElement(app, kAXFocusedWindowAttribute)
      ?? axElement(app, kAXMainWindowAttribute),
    let title = axValue(window, kAXTitleAttribute) as? String
  else {
    log("\(bundleID): no window title")
    return false
  }
  let match = title.range(of: titleNeedle, options: .caseInsensitive) != nil
  log("\(bundleID) title=\"\(title)\" match=\(match)")
  return match
}

func axValue(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
  var value: CFTypeRef?
  guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success
  else { return nil }
  return value
}

func axElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
  guard let value = axValue(element, attribute),
    CFGetTypeID(value) == AXUIElementGetTypeID()
  else { return nil }
  return (value as! AXUIElement)
}

// MARK: - Posting mouse events

let eventSource = CGEventSource(stateID: .privateState)

func postRightMouse(_ type: CGEventType, at point: CGPoint, delta: (Int64, Int64) = (0, 0)) {
  guard
    let event = CGEvent(
      mouseEventSource: eventSource, mouseType: type, mouseCursorPosition: point,
      mouseButton: .right)
  else { return }
  event.flags = []  // Hyper must not reach the page (Chess.com colors arrows by modifier)
  event.setIntegerValueField(.mouseEventClickState, value: 1)
  event.setIntegerValueField(.mouseEventDeltaX, value: delta.0)
  event.setIntegerValueField(.mouseEventDeltaY, value: delta.1)
  event.setIntegerValueField(.eventSourceUserData, value: postedMarker)
  event.post(tap: .cghidEventTap)
}

func currentPointer() -> CGPoint {
  CGEvent(source: nil)?.location ?? .zero
}

// MARK: - State machine

enum DrawState {
  case idle  // Caps up, or held outside Chess.com
  case armed(start: CGPoint)  // Caps held on Chess.com, pointer not moved yet
  case drawing  // right button is down; movement is a right-button drag
  case cancelled  // a key or click joined Caps: do nothing until Caps is up
}

var state = DrawState.idle
var hyperHeld = false

/// Releases the right button if a drag is in progress.
func endDrag(at point: CGPoint) {
  guard case .drawing = state else { return }
  postRightMouse(.rightMouseUp, at: point)
  log("drag end at \(point)")
}

func hyperChanged(_ event: CGEvent) {
  let nowHeld = event.flags.isSuperset(of: hyperFlags)
  guard nowHeld != hyperHeld else { return }
  hyperHeld = nowHeld
  log("hyper \(nowHeld ? "down" : "up")")

  if nowHeld {
    state = chessComIsFront() ? .armed(start: event.location) : .idle
    return
  }
  switch state {
  case .armed(let start):
    // Caps tapped without moving: a right click highlights the square.
    postRightMouse(.rightMouseDown, at: start)
    postRightMouse(.rightMouseUp, at: start)
    log("click at \(start)")
  case .drawing:
    endDrag(at: event.location)
  case .idle, .cancelled:
    break
  }
  state = .idle
}

/// Returns false when the original mouseMoved event must be swallowed.
func pointerMoved(_ event: CGEvent) -> Bool {
  let point = event.location
  let delta = (
    event.getIntegerValueField(.mouseEventDeltaX),
    event.getIntegerValueField(.mouseEventDeltaY)
  )
  switch state {
  case .armed(let start):
    guard hypot(point.x - start.x, point.y - start.y) >= dragThreshold else { return true }
    postRightMouse(.rightMouseDown, at: start)
    postRightMouse(.rightMouseDragged, at: point, delta: delta)
    state = .drawing
    log("drag start at \(start)")
    return false
  case .drawing:
    postRightMouse(.rightMouseDragged, at: point, delta: delta)
    return false
  case .idle, .cancelled:
    return true
  }
}

/// A key or a real click while Caps is held: it is a Hyper chord, not drawing.
func cancel(at point: CGPoint, reason: @autoclosure () -> String) {
  switch state {
  case .armed, .drawing:
    endDrag(at: point)
    state = .cancelled
    log("cancelled by \(reason())")
  case .idle, .cancelled:
    break
  }
}

// MARK: - Event tap

var eventTap: CFMachPort?

let tapCallback: CGEventTapCallBack = { _, type, event, _ in
  switch type {
  case .tapDisabledByTimeout, .tapDisabledByUserInput:
    if let eventTap { CGEvent.tapEnable(tap: eventTap, enable: true) }
  case _ where event.getIntegerValueField(.eventSourceUserData) == postedMarker:
    break
  case .flagsChanged:
    hyperChanged(event)
  case .keyDown:
    cancel(
      at: currentPointer(),
      reason: "key \(event.getIntegerValueField(.keyboardEventKeycode))")
  case .leftMouseDown, .rightMouseDown, .otherMouseDown:
    cancel(at: event.location, reason: "click")
  case .mouseMoved:
    if !pointerMoved(event) { return nil }
  default:
    break
  }
  return Unmanaged.passUnretained(event)
}

// MARK: - Main

let promptOption = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
guard AXIsProcessTrustedWithOptions([promptOption: true] as CFDictionary) else {
  fail(
    "not trusted yet; allow it under Privacy & Security → System & App Protection"
      + " Override (Accessibility before macOS 27)")
}

let watchedEvents: [CGEventType] = [
  .flagsChanged, .keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown,
]
let eventMask = watchedEvents.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
guard
  let tap = CGEvent.tapCreate(
    tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
    eventsOfInterest: eventMask, callback: tapCallback, userInfo: nil)
else { fail("could not create the event tap") }
eventTap = tap
CFRunLoopAddSource(
  CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0), .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)

// Release the right button if the helper is stopped mid-drag.
let stopSources = [SIGTERM, SIGINT, SIGHUP].map { sig -> DispatchSourceSignal in
  signal(sig, SIG_IGN)
  let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
  source.setEventHandler {
    endDrag(at: currentPointer())
    exit(0)
  }
  source.resume()
  return source
}

log("running")
CFRunLoopRun()
