// Dizzy: a menu bar app that glows a soft red border around your screen
// when you scroll, drag or fling the mouse too fast while presenting.
// The border window is excluded from screen sharing (sharingType = .none).

import AppKit

// MARK: - Settings

enum Sensitivity: String, CaseIterable {
    case relaxed, normal, strict

    var title: String {
        switch self {
        case .relaxed: return "Relaxed"
        case .normal: return "Normal"
        case .strict: return "Strict"
        }
    }

    // Speeds averaged over a short window. Points (or pixels) per second.
    var scrollLimit: Double { [.relaxed: 4500, .normal: 3000, .strict: 2000][self]! }
    var dragLimit: Double { [.relaxed: 3000, .normal: 2000, .strict: 1400][self]! }
    var moveLimit: Double { [.relaxed: 6000, .normal: 4500, .strict: 3200][self]! }
}

// MARK: - Motion tracking

struct Sample {
    let time: TimeInterval
    let amount: Double
}

final class MotionTracker {
    private let window: TimeInterval = 0.35
    private let reversalWindow: TimeInterval = 1.2
    private let reversalLimit = 3

    private var scroll: [Sample] = []
    private var drag: [Sample] = []
    private var move: [Sample] = []
    private var reversals: [TimeInterval] = []
    private var lastScrollSign: Double = 0
    private var lastPoint: NSPoint?

    func handle(_ event: NSEvent) {
        let now = ProcessInfo.processInfo.systemUptime
        switch event.type {
        case .scrollWheel:
            var dx = Double(event.scrollingDeltaX)
            var dy = Double(event.scrollingDeltaY)
            // Classic mouse wheels report lines, not pixels.
            if !event.hasPreciseScrollingDeltas { dx *= 12; dy *= 12 }
            let amount = hypot(dx, dy)
            guard amount > 0 else { return }
            scroll.append(Sample(time: now, amount: amount))

            // Count up/down direction flips: "jumping around".
            let dominant = abs(dy) >= abs(dx) ? dy : dx
            if amount > 4 {
                let sign: Double = dominant > 0 ? 1 : -1
                if lastScrollSign != 0 && sign != lastScrollSign {
                    reversals.append(now)
                }
                lastScrollSign = sign
            }

        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            let point = NSEvent.mouseLocation
            defer { lastPoint = point }
            guard let last = lastPoint else { return }
            let distance = hypot(point.x - last.x, point.y - last.y)
            guard distance > 0 else { return }
            if event.type == .mouseMoved {
                move.append(Sample(time: now, amount: distance))
            } else {
                drag.append(Sample(time: now, amount: distance))
            }

        default:
            break
        }
    }

    struct Reading {
        var scroll: Double
        var drag: Double
        var move: Double
        var reversals: Int
    }

    func read(now: TimeInterval) -> Reading {
        let cutoff = now - window
        scroll.removeAll { $0.time < cutoff }
        drag.removeAll { $0.time < cutoff }
        move.removeAll { $0.time < cutoff }
        reversals.removeAll { $0 < now - reversalWindow }

        func speed(_ s: [Sample]) -> Double { s.reduce(0) { $0 + $1.amount } / window }
        return Reading(scroll: speed(scroll), drag: speed(drag), move: speed(move), reversals: reversals.count)
    }

    /// 0 = calm, >= 1 = too fast. Higher means further over the limit.
    func intensity(now: TimeInterval, sensitivity: Sensitivity) -> (Double, Reading) {
        let r = read(now: now)
        var ratio = max(r.scroll / sensitivity.scrollLimit,
                        r.drag / sensitivity.dragLimit,
                        r.move / sensitivity.moveLimit)
        if r.reversals >= reversalLimit { ratio = max(ratio, 1.2) }
        return (ratio, r)
    }
}

// MARK: - Border overlay

final class BorderView: NSView {
    private let thickness: CGFloat = 26
    private let edgeLine: CGFloat = 3

    override func draw(_ dirtyRect: NSRect) {
        let red = NSColor.systemRed
        guard let gradient = NSGradient(starting: red.withAlphaComponent(0.85),
                                        ending: red.withAlphaComponent(0)) else { return }
        let w = bounds.width, h = bounds.height, t = thickness

        gradient.draw(in: NSRect(x: 0, y: 0, width: t, height: h), angle: 0)        // left
        gradient.draw(in: NSRect(x: w - t, y: 0, width: t, height: h), angle: 180)  // right
        gradient.draw(in: NSRect(x: 0, y: 0, width: w, height: t), angle: 90)       // bottom
        gradient.draw(in: NSRect(x: 0, y: h - t, width: w, height: t), angle: 270)  // top

        red.withAlphaComponent(0.95).setStroke()
        let line = NSBezierPath(rect: bounds.insetBy(dx: edgeLine / 2, dy: edgeLine / 2))
        line.lineWidth = edgeLine
        line.stroke()
    }
}

final class BorderWindow: NSWindow {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        sharingType = .none   // keep it out of screen sharing / recording
        alphaValue = 0
        contentView = BorderView(frame: NSRect(origin: .zero, size: screen.frame.size))
        setFrame(screen.frame, display: false)
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let defaults = UserDefaults.standard
    private let tracker = MotionTracker()
    private let debug = ProcessInfo.processInfo.environment["DIZZY_DEBUG"] != nil

    private var statusItem: NSStatusItem!
    private var windows: [BorderWindow] = []
    private var monitor: Any?
    private var timer: Timer?

    private var alpha: Double = 0
    private var hotUntil: TimeInterval = 0
    private var hotRatio: Double = 0
    private var lastDebugPrint: TimeInterval = 0

    private var enabled: Bool {
        get { defaults.object(forKey: "enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "enabled") }
    }

    private var sensitivity: Sensitivity {
        get { Sensitivity(rawValue: defaults.string(forKey: "sensitivity") ?? "") ?? .normal }
        set { defaults.set(newValue.rawValue, forKey: "sensitivity") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        buildWindows()
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
        applyEnabled()

        // Hidden flag for testing: `Dizzy --preview 3` shows the border for 3 seconds.
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--preview") {
            let seconds = i + 1 < args.count ? Double(args[i + 1]) ?? 2 : 2
            preview(seconds: seconds)
        }
    }

    // MARK: Menu

    private func rebuildMenu() {
        let button = statusItem.button
        button?.image = NSImage(systemSymbolName: "tortoise.fill", accessibilityDescription: "Dizzy")
        button?.image?.isTemplate = true
        button?.appearsDisabled = !enabled

        let menu = NSMenu()

        let toggle = NSMenuItem(title: "Watch my mouse", action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.state = enabled ? .on : .off
        toggle.target = self
        menu.addItem(toggle)

        let sens = NSMenuItem(title: "Sensitivity", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for s in Sensitivity.allCases {
            let item = NSMenuItem(title: s.title, action: #selector(pickSensitivity(_:)), keyEquivalent: "")
            item.representedObject = s.rawValue
            item.state = s == sensitivity ? .on : .off
            item.target = self
            sub.addItem(item)
        }
        sens.submenu = sub
        menu.addItem(sens)

        let previewItem = NSMenuItem(title: "Preview border", action: #selector(previewClicked), keyEquivalent: "")
        previewItem.target = self
        menu.addItem(previewItem)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Dizzy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)

        statusItem.menu = menu
    }

    @objc private func toggleEnabled() {
        enabled.toggle()
        applyEnabled()
    }

    @objc private func pickSensitivity(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let s = Sensitivity(rawValue: raw) {
            sensitivity = s
        }
        rebuildMenu()
    }

    @objc private func previewClicked() {
        preview(seconds: 1.5)
    }

    private func preview(seconds: Double) {
        hotUntil = ProcessInfo.processInfo.systemUptime + seconds
        hotRatio = 1.3
        startTimer()
    }

    // MARK: Monitoring

    private func applyEnabled() {
        if enabled {
            if monitor == nil {
                monitor = NSEvent.addGlobalMonitorForEvents(
                    matching: [.scrollWheel, .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
                ) { [weak self] event in
                    self?.tracker.handle(event)
                    self?.startTimer()
                }
            }
        } else {
            if let m = monitor { NSEvent.removeMonitor(m) }
            monitor = nil
        }
        rebuildMenu()
    }

    // The timer only runs while there is motion or a visible border.
    private func startTimer() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let (ratio, reading) = tracker.intensity(now: now, sensitivity: sensitivity)

        if enabled && ratio >= 1 {
            hotRatio = now < hotUntil ? max(ratio, hotRatio) : ratio
            hotUntil = now + 0.5
        }

        if debug && now - lastDebugPrint > 0.25 && (reading.scroll + reading.drag + reading.move) > 0 {
            lastDebugPrint = now
            print(String(format: "scroll %5.0f  drag %5.0f  move %5.0f  flips %d  -> %.2f",
                         reading.scroll, reading.drag, reading.move, reading.reversals, ratio))
        }

        let hot = now < hotUntil
        let target = hot ? min(1.0, max(0.55, 0.55 + (hotRatio - 1) * 0.9)) : 0
        let rate = target > alpha ? 0.35 : 0.07   // quick in, gentle out
        alpha += (target - alpha) * rate
        if !hot && alpha < 0.01 { alpha = 0; hotRatio = 0 }

        for w in windows {
            w.alphaValue = alpha
            if alpha > 0, !w.isVisible { w.orderFrontRegardless() }
            if alpha == 0, w.isVisible { w.orderOut(nil) }
        }

        let calm = reading.scroll + reading.drag + reading.move == 0
        if alpha == 0 && calm {
            timer?.invalidate()
            timer = nil
        }
    }

    // MARK: Screens

    @objc private func screensChanged() {
        buildWindows()
    }

    private func buildWindows() {
        windows.forEach { $0.orderOut(nil) }
        windows = NSScreen.screens.map { BorderWindow(screen: $0) }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
