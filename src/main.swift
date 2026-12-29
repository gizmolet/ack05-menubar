// ACK05 Remote: turns the buttons of the XPPen ACK05 into the shortcuts of buttons.json. Lives in the menu bar, no Dock icon, no network.
//   --selftest          checks the core
//   --check file        checks a buttons.json
//   --snapshot folder   draws the setup window and the mode label into files
import AppKit
import CoreBluetooth
import IOKit.hid
import ServiceManagement

let defaultsURL = Bundle.main.url(forResource: "buttons", withExtension: "json") ?? URL(fileURLWithPath: "buttons.json")
enum Files {
    /// ~/Library/Application Support/ACK05Remote/buttons.json, or the file it links to. The default one is copied there on the first start.
    static let buttons: URL = {
        let m = FileManager.default, d = m.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ACK05Remote"), f = d.appendingPathComponent("buttons.json").resolvingSymlinksInPath()
        if !m.fileExists(atPath: f.path) { try? m.createDirectory(at: d, withIntermediateDirectories: true); try? m.copyItem(at: defaultsURL, to: f) }
        return f
    }()
    static let log = buttons.deletingLastPathComponent().appendingPathComponent("remote-log.txt")
}

/// Black drawing with transparency: macOS paints it white or black to match the menu bar
let menuIcon: NSImage? = { let i = Bundle.main.image(forResource: "menubar") ?? NSImage(systemSymbolName: "dpad", accessibilityDescription: nil); i?.size = NSSize(width: 20, height: 20); i?.isTemplate = true; return i }()
/// The same drawing in orange: something needs a look, the first line of the menu says what
let orangeIcon: NSImage? = menuIcon.flatMap { m in
    guard let b = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 60, pixelsHigh: 60, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    b.size = m.size; let r = NSRect(origin: .zero, size: m.size); NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: b); m.draw(in: r); NSColor.keyOrange.set(); r.fill(using: .sourceAtop); NSGraphicsContext.restoreGraphicsState()
    let i = NSImage(size: m.size); i.addRepresentation(b); return i
}

final class Log {
    private var file: FileHandle?, size = 0; private let clock = DateFormatter()
    init() { clock.dateFormat = "MM-dd HH:mm:ss.SSS"; open() }
    private func open() { let d = Darwin.open(Files.log.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644); file = d < 0 ? nil : FileHandle(fileDescriptor: d, closeOnDealloc: true); size = 0 }
    func write(_ s: String) { if size > 1_000_000 { try? file?.close(); open() }; let d = Data("\(clock.string(from: Date())) \(s)\n".utf8); size += d.count; try? file?.write(contentsOf: d) }
}

/// The remote itself: finds it, takes it exclusively (macOS then does not get the factory shortcuts), decodes the signals
final class Remote {
    var onSignal: (Signal) -> Void = { _ in }, onChange: () -> Void = {}
    private(set) var connected = 0, busy = false; let log: Log
    private var manager: IOHIDManager?, known: Set<IOHIDDevice> = [], open: [IOHIDDevice: UnsafeMutablePointer<UInt8>] = [:], decoder = Decoder()
    init(_ log: Log) { self.log = log }
    func start() {
        guard manager == nil else { return }
        let m = IOHIDManagerCreate(kCFAllocatorDefault, 0), me = Unmanaged.passUnretained(self).toOpaque(); manager = m
        IOHIDManagerSetDeviceMatching(m, [kIOHIDVendorIDKey: 0x28BD, kIOHIDProductIDKey: 0x0202] as CFDictionary)
        IOHIDManagerRegisterDeviceMatchingCallback(m, { c, _, _, d in let r = Unmanaged<Remote>.fromOpaque(c!).takeUnretainedValue(); r.known.insert(d); r.take() }, me)
        IOHIDManagerRegisterDeviceRemovalCallback(m, { c, _, _, d in Unmanaged<Remote>.fromOpaque(c!).takeUnretainedValue().gone(d) }, me)
        IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }
    /// Also called once a second: another program may let the remote go
    func take() {
        var failed = false
        for d in known where open[d] == nil {
            guard IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeSeizeDevice)) == kIOReturnSuccess else { failed = true; continue }
            let n = max(IOHIDDeviceGetProperty(d, kIOHIDMaxInputReportSizeKey as CFString) as? Int ?? 64, 64), b = UnsafeMutablePointer<UInt8>.allocate(capacity: n); open[d] = b
            IOHIDDeviceRegisterInputReportCallback(d, b, n, { c, _, _, _, _, r, len in Unmanaged<Remote>.fromOpaque(c!).takeUnretainedValue().report(Array(UnsafeBufferPointer(start: r, count: len))) }, Unmanaged.passUnretained(self).toOpaque())
            IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue); log.write("remote connected")
        }
        if failed != busy { log.write(failed ? "another program holds the remote" : "the remote is free") }
        if failed != busy || open.count != connected { busy = failed; connected = open.count; onChange() }
    }
    private func gone(_ d: IOHIDDevice) { known.remove(d); if open.removeValue(forKey: d) != nil { log.write("remote gone") }; decoder.reset().forEach(onSignal); connected = open.count; if known.isEmpty { busy = false }; onChange() }
    func letGo() {
        for (d, _) in open { IOHIDDeviceUnscheduleFromRunLoop(d, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue); IOHIDDeviceClose(d, 0) }
        open = [:]; decoder.reset().forEach(onSignal); connected = 0; onChange()
    }
    private func report(_ r: [UInt8]) {
        let s = decoder.feed(r, at: ProcessInfo.processInfo.systemUptime)
        log.write(r.prefix(8).map { String(format: "%02X", $0) }.joined(separator: " ") + "  " + s.map { "\($0)" }.joined(separator: ", ")); s.forEach(onSignal)
    }
}

/// Battery level over Bluetooth. Listens until the first message, a few seconds, and lets go: the buttons do not depend on it. Sends no commands
final class Battery: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    var onLevel: (Int, Bool) -> Void = { _, _ in }, onNote: (String) -> Void = { _ in }; private var central: CBCentralManager?, remote: CBPeripheral?, asked = -Double.infinity
    private let service = CBUUID(string: "FFE0"), hid = CBUUID(string: "1812"); private var last = ""
    private func note(_ s: String) { if s != last { last = s; onNote(s) } }
    /// Does nothing when the last question is younger than that many seconds. The very first one makes macOS ask for the Bluetooth permission
    func ask(after: Double) {
        let now = ProcessInfo.processInfo.systemUptime; guard remote == nil, now - asked >= after else { return }; asked = now
        if let c = central { look(c) } else { central = CBCentralManager(delegate: self, queue: nil, options: [CBCentralManagerOptionShowPowerAlertKey: false]) }
    }
    private func look(_ c: CBCentralManager) {
        guard c.state == .poweredOn, remote == nil else { return }
        // macOS itself uses the remote as a keyboard and may know only that service of it, so asking for FFE0 alone can miss it
        let all = c.retrieveConnectedPeripherals(withServices: [hid, service])
        guard let p = all.first(where: { $0.name?.contains("ACK05") == true }) else { return note("the remote is not among \(all.count) Bluetooth devices") }
        remote = p; p.delegate = self; c.connect(p); DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in if self?.remote === p { self?.note("no answer"); self?.done() } }
    }
    private func done() { if let p = remote { remote = nil; central?.cancelPeripheralConnection(p) } }
    func centralManagerDidUpdateState(_ c: CBCentralManager) { if c.state == .poweredOn { look(c) } else { remote = nil; note(c.state == .unauthorized ? "Bluetooth is not allowed" : "Bluetooth is not ready, state \(c.state.rawValue)") } }
    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) { p.discoverServices([service]) }
    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { remote = nil; note("no connection") }
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { if remote === p { remote = nil } }
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) { p.services?.filter { $0.uuid == service }.forEach { p.discoverCharacteristics(nil, for: $0) } }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) { s.characteristics?.filter { $0.properties.contains(.notify) }.forEach { p.setNotifyValue(true, for: $0) } }
    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) { if c.service?.characteristics?.contains(where: \.isNotifying) != true, last == "ok" { done() } }
    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) { if let b = battery([UInt8](c.value ?? Data())) { last = "ok"; onLevel(b.level, b.charging); c.service?.characteristics?.filter(\.isNotifying).forEach { p.setNotifyValue(false, for: $0) } } }
}

/// Presses the shortcuts
final class Player {
    var buttons: Buttons? { didSet { releaseAll(); if mode >= (buttons?.modes.count ?? 0) { mode = 0 } } }
    var mode = 0, onMode: (String) -> Void = { _ in }
    var post: (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }
    private var held: [String: Action] = [:], timer: Timer?
    /// The speed set for the keyboard, but never faster than a sane limit: zero would erase everything at once
    static let delay = NSEvent.keyRepeatDelay > 0.1 ? NSEvent.keyRepeatDelay : 0.4, interval = NSEvent.keyRepeatInterval > 0.01 ? NSEvent.keyRepeatInterval : 0.08
    func handle(_ s: Signal) {
        guard let b = buttons else { return }
        switch s {
        case .down(let n):
            guard let k = b.keys[n] else { return }
            releaseAll(); held[n] = k.action; k.action.events(down: true).forEach(post)
            if k.again { let t = Timer(timeInterval: Player.interval, repeats: true) { [weak self] _ in k.action.again().forEach { self?.post($0) } }; t.fireDate = Date(timeIntervalSinceNow: Player.delay); RunLoop.main.add(t, forMode: .common); timer = t }
        case .up(let n): if held[n] != nil { releaseAll() }
        case .left, .right: let m = b.modes[mode], c = s == .left ? m.left : m.right; releaseAll(); (c.events(down: true) + c.events(down: false)).forEach(post)
        case .center: mode = (mode + 1) % b.modes.count; onMode(b.modes[mode].label)
        }
    }
    func releaseAll() { timer?.invalidate(); timer = nil; held.values.forEach { $0.events(down: false).forEach(post) }; held = [:] }
}

/// Short label with the dial mode, never takes the focus
final class Hud {
    private let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 168, height: 52), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true), text = NSTextField(labelWithString: ""); private var hide: DispatchWorkItem?
    let view = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 168, height: 52))
    init() {
        view.material = .hudWindow; view.state = .active; view.wantsLayer = true; view.layer?.cornerRadius = 14; view.layer?.masksToBounds = true
        text.font = .systemFont(ofSize: 20, weight: .semibold); text.alignment = .center; text.frame = NSRect(x: 0, y: 13, width: 168, height: 26); view.addSubview(text)
        panel.contentView = view; panel.isOpaque = false; panel.backgroundColor = .clear; panel.level = .statusBar; panel.ignoresMouseEvents = true; panel.hidesOnDeactivate = false; panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    }
    func set(_ s: String) { text.stringValue = s }
    func show(_ s: String) {
        set(s); hide?.cancel(); let f = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame; panel.setFrame(NSRect(x: f.midX - 84, y: f.minY + 90, width: 168, height: 52), display: true); panel.orderFrontRegardless()
        let w = DispatchWorkItem { [panel] in panel.orderOut(nil) }; hide = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: w)
    }
}

/// A menu line in two columns: the name at the left, what belongs to it in grey at the right edge
func columns(_ left: String, _ right: String, width: CGFloat, dim: Bool = false) -> NSAttributedString {
    let p = NSMutableParagraphStyle(); p.tabStops = [NSTextTab(textAlignment: .right, location: width)]; let f = NSFont.menuFont(ofSize: 0)
    let s = NSMutableAttributedString(string: left, attributes: [.font: f, .foregroundColor: dim ? NSColor.secondaryLabelColor : .labelColor, .paragraphStyle: p])
    s.append(NSAttributedString(string: "\t" + right, attributes: [.font: f, .foregroundColor: dim ? NSColor.labelColor : .secondaryLabelColor, .paragraphStyle: p])); return s
}
/// The narrowest width in which no line of the menu runs into its right column
func columnWidth(_ lines: [(String, String)]) -> CGFloat { let f = [NSAttributedString.Key.font: NSFont.menuFont(ofSize: 0)]; return max(190, lines.map { ($0.0 as NSString).size(withAttributes: f).width + ($0.1 as NSString).size(withAttributes: f).width + 28 }.max() ?? 0).rounded(.up) }
/// What the dial does to the left and to the right: two columns of the same width with a line between them, the text in the middle of each
enum Dial {
    static let pad: CGFloat = 8, head = ("↺", "↻")
    static func half(_ p: [(String, String)]) -> CGFloat { (p.flatMap { [$0.0, $0.1] }.map { ($0 as NSString).size(withAttributes: [.font: Row.font]).width }.max() ?? 0).rounded(.up) + 2 * pad }
    /// edge is the right end of the second column
    static func draw(_ p: (String, String), half: CGFloat, edge: CGFloat, y: CGFloat, height: CGFloat, color: NSColor, line: NSColor) {
        for (s, x) in [(p.0, edge - 1.5 * half), (p.1, edge - 0.5 * half)] { let t = NSAttributedString(string: s, attributes: [.font: Row.font, .foregroundColor: color]), z = t.size(); t.draw(at: NSPoint(x: x - z.width / 2, y: y + (height - z.height) / 2)) }
        line.setFill(); NSRect(x: (edge - half).rounded(), y: y, width: 1, height: height).fill()
    }
}
/// A line of the menu with text at both ends. macOS keeps a column at the right free for arrows and shortcuts, a plain title never gets there, so these lines are drawn here
final class Row: NSView {
    static let left: CGFloat = 24, right: CGFloat = 14, gap: CGFloat = 28, font = NSFont.menuFont(ofSize: 0)
    private let glow = NSVisualEffectView(); let dim: Bool, on: Bool, pair: (String, String)?, half: CGFloat; var texts: (String, String)
    var lit = false { didSet { glow.isHidden = !lit; needsDisplay = true } }
    init(_ l: String, _ r: String = "", dim: Bool = false, on: Bool = false, pair: (String, String)? = nil, half: CGFloat = 0) {
        texts = (l, r); self.dim = dim; self.on = on; self.pair = pair; self.half = half; super.init(frame: NSRect(x: 0, y: 0, width: 0, height: 22)); autoresizingMask = [.width]; fit()
        glow.material = .selection; glow.state = .active; glow.isEmphasized = true; glow.isHidden = true; glow.wantsLayer = true; glow.layer?.cornerRadius = 5; glow.frame = bounds.insetBy(dx: 5, dy: 0); glow.autoresizingMask = [.width]; addSubview(glow)
        let t = Text(frame: bounds); t.row = self; t.autoresizingMask = [.width]; addSubview(t)
    }
    required init?(coder: NSCoder) { fatalError() }
    func set(_ l: String, _ r: String) { if texts != (l, r) { texts = (l, r); fit(); subviews.last?.needsDisplay = true } }
    private func fit() { let w = [texts.0, texts.1].map { ceil(($0 as NSString).size(withAttributes: [.font: Row.font]).width) }; setFrameSize(NSSize(width: max(230, frame.width, Row.left + w[0] + (pair != nil ? Row.gap + 2 * half - 2 * Dial.pad : w[1] > 0 ? Row.gap + w[1] : 0) + Row.right), height: 22)) }
    override var needsDisplay: Bool { didSet { subviews.last?.needsDisplay = true } }
    override func mouseUp(with e: NSEvent) { guard let i = enclosingMenuItem, i.isEnabled, let m = i.menu else { return }; m.cancelTracking(); m.performActionForItem(at: m.index(of: i)) }
    override func accessibilityLabel() -> String? { pair.map { on || !dim ? "\(texts.0), left \($0.0), right \($0.1)" : texts.0 } ?? "\(texts.0) \(texts.1)" }
    /// Lies above the highlight
    final class Text: NSView {
        weak var row: Row?
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
        override func draw(_ d: NSRect) {
            guard let r = row else { return }; let main = r.lit ? NSColor.selectedMenuItemTextColor : r.dim ? .secondaryLabelColor : .labelColor, side = r.lit ? NSColor.selectedMenuItemTextColor : r.dim ? .labelColor : .secondaryLabelColor
            func put(_ s: String, _ c: NSColor, _ x: (CGFloat) -> CGFloat) { let t = NSAttributedString(string: s, attributes: [.font: Row.font, .foregroundColor: c]), z = t.size(); t.draw(at: NSPoint(x: x(z.width), y: (bounds.height - z.height) / 2)) }
            put(r.texts.0, main) { _ in Row.left }; put(r.texts.1, side) { self.bounds.width - Row.right - $0 }
            if let p = r.pair { Dial.draw(p, half: r.half, edge: bounds.width - Row.right + Dial.pad, y: 0, height: bounds.height, color: r.lit ? main : .secondaryLabelColor, line: r.lit ? .clear : NSColor.labelColor.withAlphaComponent(0.25))  /* separatorColor all but disappears on the see-through menu */ }
            if r.on, let k = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 10, weight: .bold).applying(.init(paletteColors: [main]))) { k.draw(in: NSRect(x: 15 - k.size.width / 2, y: (bounds.height - k.size.height) / 2, width: k.size.width, height: k.size.height)) }
        }
    }
}
struct State { var listen = false, post = false, driver = false, connected = false, busy = false, paused = false, problem: String?, level: Int?, charging = false
    /// The remote starts to blink red at the same level
    var low: Bool { connected && !charging && (level ?? 100) <= 20 }
    var ready: Bool { listen && post && !driver }
    var charge: String { connected && ready && !busy && problem == nil ? level.map { (charging ? "charging " : "") + "\($0)%" } ?? "" : "" }
    var line: String {
        if let problem { return "buttons.json: \(problem)" }
        if !listen || !post { return "Permissions are missing" }; if paused { return "Paused, the remote is released" }
        if busy { return "Another program holds the remote" }; if driver { return "The XPPen program is running, quit it" }
        return connected ? "Remote connected" : "Remote is asleep or off"
    }
}

/// The colours of the remote: orange asks for something, grey is done
extension NSColor { static let keyOrange = NSColor(srgbRed: 0.906, green: 0.247, blue: 0.043, alpha: 1), keyGrey = NSColor(srgbRed: 0.431, green: 0.416, blue: 0.408, alpha: 1) }

/// A button that looks like a key of the remote
final class Key: NSButton {
    var color = NSColor.keyGrey
    override func draw(_ r: NSRect) {
        (isHighlighted ? color.blended(withFraction: 0.25, of: .black) ?? color : color).setFill(); let shape = NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7); shape.fill()
        let t = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.white]), z = t.size(); t.draw(at: NSPoint(x: (bounds.width - z.width) / 2, y: (bounds.height - z.height) / 2))
    }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill() }
}

/// The first start: what is still missing, one button per line
final class Setup: NSObject {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 268), styleMask: [.titled, .closable], backing: .buffered, defer: false), box = NSView(frame: NSRect(x: 0, y: 0, width: 520, height: 268))
    private var marks: [NSImageView] = [], buttons: [Key] = []; let restart = Key(title: "Restart", target: nil, action: nil)
    init(listen: Selector, post: Selector, again: Selector, target: AnyObject) {
        super.init(); window.isReleasedWhenClosed = false; window.contentView = box
        func label(_ s: String, _ r: NSRect, _ size: CGFloat, _ w: NSFont.Weight, _ c: NSColor) -> NSTextField { let t = NSTextField(wrappingLabelWithString: s); t.isSelectable = false; t.frame = r; t.font = .systemFont(ofSize: size, weight: w); t.textColor = c; box.addSubview(t); return t }
        let rows: [(String, String, Selector?)] = [("Input Monitoring", "to hear the remote", listen), ("Accessibility", "to press shortcuts for you", post), ("XPPen program is closed", "two programs cannot share one remote", nil)]
        for (i, r) in rows.enumerated() {
            let y = CGFloat(204 - i * 56); let m = NSImageView(frame: NSRect(x: 22, y: y - 7, width: 30, height: 30)); m.wantsLayer = true; m.layer?.cornerRadius = 7; m.imageScaling = .scaleNone; m.contentTintColor = .white; box.addSubview(m); marks.append(m)
            _ = label(r.0, NSRect(x: 64, y: y + 7, width: 300, height: 20), 14, .semibold, .labelColor); _ = label(r.1, NSRect(x: 64, y: y - 11, width: 300, height: 18), 12, .regular, .secondaryLabelColor)
            if let s = r.2 { let b = Key(title: "Open", target: target, action: s); b.color = .keyOrange; b.frame = NSRect(x: 388, y: y - 7, width: 110, height: 30); box.addSubview(b); buttons.append(b) }
        }
        _ = label("Switch ACK05 Remote on in both lists, then press Restart.", NSRect(x: 20, y: 29, width: 360, height: 16), 12, .regular, .secondaryLabelColor)
        restart.target = target; restart.action = again; restart.keyEquivalent = "\r"; restart.frame = NSRect(x: 388, y: 22, width: 110, height: 30); box.addSubview(restart)
    }
    /// Until everything has worked once, the title says that this is the first launch
    static let first = "ACK05 Remote: first launch"
    func update(_ s: State) {
        if s.ready { UserDefaults.standard.set(true, forKey: "wasReady") }
        window.title = UserDefaults.standard.bool(forKey: "wasReady") ? "ACK05 Remote" : Setup.first
        for (i, ok) in [s.listen, s.post, !s.driver].enumerated() { marks[i].image = NSImage(systemSymbolName: ok ? "checkmark" : "xmark", accessibilityDescription: ok ? "done" : "missing")?.withSymbolConfiguration(.init(pointSize: 13, weight: .bold)); marks[i].layer?.backgroundColor = (ok ? NSColor.keyGrey : .keyOrange).cgColor; if i < 2 { buttons[i].isHidden = ok } } }
}

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let log = Log(), player = Player(), hud = Hud(), battery = Battery(); lazy var remote = Remote(log); var state = State(), item: NSStatusItem!, top: NSMenuItem?, stamp: Date?
    lazy var setup = Setup(listen: #selector(openListen), post: #selector(openPost), again: #selector(relaunch), target: self)
    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength); let menu = NSMenu(); menu.delegate = self; menu.autoenablesItems = false; item.menu = menu
        state.listen = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted; state.post = CGPreflightPostEventAccess(); log.write("start, listen \(state.listen), post \(state.post), login item \(SMAppService.mainApp.status == .enabled)")
        player.onMode = { [hud] in hud.show($0) }; remote.onSignal = { [player] in player.handle($0) }; remote.onChange = { [weak self] in guard let s = self else { return }; if s.remote.connected == 0 { s.state.level = nil }; s.refresh() }
        battery.onNote = { [log] in log.write("battery: \($0)") }
        battery.onLevel = { [weak self] l, c in guard let s = self else { return }; if s.state.level != l || s.state.charging != c { s.log.write("battery \(l)%\(c ? ", charging" : "")") }; s.state.level = l; s.state.charging = c; s.refresh() }
        load(); if state.listen && state.post { remote.start() } else { if !state.listen { _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }; if !state.post { _ = CGRequestPostEventAccess() } }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }; RunLoop.main.add(t, forMode: .common); tick(); if state.ready { UserDefaults.standard.set(true, forKey: "wasReady") } else { showSetup() }
    }
    func applicationWillTerminate(_ n: Notification) { player.releaseAll(); log.write("quit") }
    func tick() {
        state.driver = NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == "com.ugee.PenTablet" }
        if !state.listen { state.listen = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted }; if !state.post { state.post = CGPreflightPostEventAccess() }
        if let d = (try? FileManager.default.attributesOfItem(atPath: Files.buttons.path))?[.modificationDate] as? Date, d != stamp { load() }
        if !state.paused { remote.take() }; refresh(); if state.connected { battery.ask(after: state.level == nil ? 15 : 600) }
    }
    func load() {
        stamp = (try? FileManager.default.attributesOfItem(atPath: Files.buttons.path))?[.modificationDate] as? Date
        do { player.buttons = try Buttons(Data(contentsOf: Files.buttons)); state.problem = nil } catch let p as Problem { state.problem = p.text } catch { state.problem = "the file is missing" }
        log.write("buttons.json: \(state.problem ?? "ok")")
    }
    func refresh() {
        state.connected = remote.connected > 0; state.busy = remote.busy; let bad = state.problem != nil || !state.ready || state.busy
        item.button?.image = bad || state.low ? orangeIcon : menuIcon; item.button?.setAccessibilityLabel(state.line + " " + state.charge); if let t = top { header(t) }; item.button?.appearsDisabled = !bad && (state.paused || !state.connected); item.button?.toolTip = state.charge.isEmpty ? state.line : "\(state.line), \(state.charge)"; setup.update(state)
    }
    /// First line of the menu: the state at the left, the charge at the right
    func header(_ i: NSMenuItem) { i.title = state.line; if let v = i.view as? Row { v.set(state.line, state.charge) } else { i.view = Row(state.line, state.charge, dim: true) } }
    func menu(_ m: NSMenu, willHighlight item: NSMenuItem?) { for i in m.items { if let v = i.view as? Row, v.lit != (i === item && i.isEnabled) { v.lit.toggle() } } }
    func menuNeedsUpdate(_ m: NSMenu) {
        let dial = (player.buttons?.modes ?? []).map { ($0.left.text, $0.right.text) }, half = Dial.half(dial)
        m.removeAllItems(); func add(_ s: String, _ a: Selector? = nil, on: Bool = false, tag: Int = 0) { let i = NSMenuItem(title: s, action: a, keyEquivalent: ""); i.target = self; i.isEnabled = a != nil; i.state = on ? .on : .off; i.tag = tag; m.addItem(i) }
        if state.connected { battery.ask(after: 5) }; add(state.line); top = m.items.first; header(m.items[0]); if !state.ready { add("What is missing…", #selector(showSetup)) }; m.addItem(.separator())
        if let b = player.buttons {
            add("Dial"); m.items.last?.view = Row("Dial", dim: true, pair: Dial.head, half: half); for (i, x) in b.modes.enumerated() { add(x.label, #selector(pick(_:)), on: i == player.mode, tag: i); m.items.last?.view = Row(x.label, on: i == player.mode, pair: dial[i], half: half) }
            m.addItem(.separator()); let sub = NSMenu(); sub.autoenablesItems = false; let keys = Buttons.names.compactMap { b.keys[$0] }
            for k in keys { let i = NSMenuItem(title: k.label, action: nil, keyEquivalent: ""); i.view = Row(k.label, k.action.text); i.isEnabled = false; sub.addItem(i) }
            let i = NSMenuItem(title: "Buttons", action: nil, keyEquivalent: ""); i.submenu = sub; m.addItem(i)
        }
        add("Edit buttons…", #selector(edit)); add("Show settings folder", #selector(reveal)); m.addItem(.separator())
        add("Pause", #selector(pause), on: state.paused); add("Launch at login", #selector(login), on: SMAppService.mainApp.status == .enabled); add("Quit", #selector(quit))
    }
    @objc func pick(_ i: NSMenuItem) { player.mode = i.tag; if let b = player.buttons { hud.show(b.modes[i.tag].label) } }
    @objc func edit() { NSWorkspace.shared.open([Files.buttons], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"), configuration: NSWorkspace.OpenConfiguration()) }
    @objc func reveal() { NSWorkspace.shared.activateFileViewerSelecting([Files.buttons]) }
    @objc func pause() { state.paused.toggle(); if state.paused { remote.letGo() } else { remote.take() }; refresh() }
    @objc func login() {
        do { if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() } } catch { log.write("login item: \(error)") }
        if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }; log.write("login item status \(SMAppService.mainApp.status.rawValue)")
    }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func showSetup() { setup.update(state); setup.window.center(); setup.window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) }
    func settings(_ p: String) { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(p)")!) }
    @objc func openListen() { settings("Privacy_ListenEvent") }
    @objc func openPost() { settings("Privacy_Accessibility") }
    @objc func relaunch() { let c = NSWorkspace.OpenConfiguration(); c.createsNewApplicationInstance = true; NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: c) { a, _ in if a != nil { DispatchQueue.main.async { NSApp.terminate(nil) } } } }
}

let testButtons = Data(#"{"K5":{"keys":"cmd+c"},"K7":{"keys":"return"},"K8":{"keys":"cmd+z"},"K9":{"keys":"ctrl+opt+6"},"K10":{"keys":"opt+delete","repeat":true},"dial":[{"label":"a","left":"ctrl+opt+3","right":"ctrl+opt+4"},{"label":"b","left":"ctrl+opt+1","right":"ctrl+opt+2"},{"label":"c","left":"cmd+-","right":"cmd+="}]}"#.utf8)
func playerTest() -> Bool {
    var ok = true, out: [(Int64, CGEventType)] = []; let p = Player(); p.post = { out.append(($0.getIntegerValueField(.keyboardEventKeycode), $0.type)) }; guard let b = try? Buttons(testButtons) else { return false }; p.buttons = b
    func check(_ what: String, _ s: [Signal], _ want: [Int64]) { out = []; s.forEach(p.handle); if out.map(\.0) != want { ok = false; print("FAIL \(what): \(out)") } }
    check("enter", [.down("K7"), .up("K7")], [36, 36]); check("shortcut", [.down("K9"), .up("K9")], [59, 58, 22, 22, 58, 59]); check("first mode", [.left, .right], [59, 58, 20, 20, 58, 59, 59, 58, 21, 21, 58, 59])
    check("second mode", [.center, .left], [59, 58, 18, 18, 58, 59]); check("third mode", [.center, .right], [55, 24, 24, 55]); check("first mode again", [.center, .left], [59, 58, 20, 20, 58, 59]); check("second key lets the first go", [.down("K5"), .down("K8"), .up("K5"), .up("K8")], [55, 8, 8, 55, 55, 6, 6, 55])
    out = []; p.handle(.down("K10")); RunLoop.main.run(until: Date(timeIntervalSinceNow: Player.delay + 4.5 * Player.interval)); p.handle(.up("K10")); let n = out.count; RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
    if n < 6 || n > 11 || out.count != n || out.last!.0 != 58 { ok = false; print("FAIL repeat: \(n) then \(out.count)") } else { print("held backspace: \(n - 4) repeats, stops on release") }
    print(ok ? "player ok" : "player failed"); return ok
}
let args = CommandLine.arguments
if args.contains("--selftest") { let a = selftest(defaultsURL), b = playerTest(); exit(a && b ? 0 : 1) }
if let i = args.firstIndex(of: "--check"), args.count > i + 1 {
    do { let b = try Buttons(Data(contentsOf: URL(fileURLWithPath: args[i + 1]))); print("ok: \(b.keys.count) buttons, \(b.modes.count) dial modes"); exit(0) } catch let p as Problem { print(p.text) } catch { print("cannot read the file") }; exit(1)
}
let app = NSApplication.shared
if let i = args.firstIndex(of: "--snapshot"), args.count > i + 1 {
    /// A window drawn around the content, for the picture in the README
    final class Frame: NSView {
        override func draw(_ r: NSRect) {
            let b = bounds.insetBy(dx: 0.5, dy: 0.5), shape = NSBezierPath(roundedRect: b, xRadius: 11, yRadius: 11); NSColor(white: 0.15, alpha: 1).setFill(); shape.fill()
            NSGraphicsContext.saveGraphicsState(); shape.addClip(); NSColor(white: 0.2, alpha: 1).setFill(); NSRect(x: 0, y: b.maxY - 30, width: bounds.width, height: 31).fill(); NSColor(white: 0.08, alpha: 1).setFill(); NSRect(x: 0, y: b.maxY - 30.5, width: bounds.width, height: 0.5).fill(); NSGraphicsContext.restoreGraphicsState()
            for (i, c) in [(1.0, 0.373, 0.341), (0.996, 0.737, 0.18), (0.157, 0.784, 0.251)].enumerated() { NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1).setFill(); NSBezierPath(ovalIn: NSRect(x: 12 + CGFloat(i) * 20, y: b.maxY - 21, width: 12, height: 12)).fill() }
            let t = NSAttributedString(string: Setup.first, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .bold), .foregroundColor: NSColor(white: 0.87, alpha: 1)]), z = t.size(); t.draw(at: NSPoint(x: (bounds.width - z.width) / 2, y: b.maxY - 15 - z.height / 2))
            NSColor(white: 1, alpha: 0.18).setStroke(); shape.lineWidth = 1; shape.stroke()
        }
    }
    func save(_ v: NSView, _ n: String) { v.appearance = NSAppearance(named: .darkAqua); let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width) * 2, pixelsHigh: Int(v.bounds.height) * 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!; r.size = v.bounds.size; v.cacheDisplay(in: v.bounds, to: r); try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[i + 1]).appendingPathComponent(n)) }
    let s = Setup(listen: #selector(App.openListen), post: #selector(App.openPost), again: #selector(App.relaunch), target: NSObject()); s.update(State(listen: true, driver: true)); let w = Frame(frame: NSRect(x: 0, y: 0, width: 520, height: 298)); w.addSubview(s.box); save(w, "setup.png")
    let h = Hud(); h.set("volume"); save(h.view, "hud.png")
    /// The right end of the menu bar twice, for the picture in the README: usual and with a low battery
    final class Bar: NSView {
        let icon: NSImage?, note: String; init(_ i: NSImage?, _ n: String) { icon = i; note = n; super.init(frame: NSRect(x: 0, y: 0, width: 520, height: 78)) }; required init?(coder: NSCoder) { nil }
        override func draw(_ r: NSRect) {
            let strip = NSRect(x: 0, y: 38, width: 520, height: 40); NSColor(white: 0.13, alpha: 1).setFill(); NSBezierPath(roundedRect: strip, xRadius: 10, yRadius: 10).fill(); let c = strip.midY; var x = strip.maxX - 18
            func text(_ s: String, _ f: NSFont, _ col: NSColor, _ px: CGFloat, _ y: CGFloat, right: Bool = false) -> CGFloat { let t = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: col]), z = t.size(); t.draw(at: NSPoint(x: right ? px - z.width : px, y: y - z.height / 2)); return z.width }
            x -= text("Tue Jan 12  9:41", .menuBarFont(ofSize: 15), .white, x, c, right: true) + 18
            for n in ["switch.2", "wifi"] {
                guard let m = NSImage(systemSymbolName: n, accessibilityDescription: nil)?.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 15, weight: .medium).applying(.init(paletteColors: [.white]))) else { continue }
                x -= m.size.width; m.draw(at: NSPoint(x: x, y: c - m.size.height / 2), from: .zero, operation: .sourceOver, fraction: 1); x -= 20
            }
            if let m = icon { x -= 24; let q = NSRect(x: x, y: c - 12, width: 24, height: 24); if m.isTemplate { NSGraphicsContext.saveGraphicsState(); let w = NSImage(size: NSSize(width: 72, height: 72)); w.lockFocus(); m.draw(in: NSRect(x: 0, y: 0, width: 72, height: 72)); NSColor.white.set(); NSRect(x: 0, y: 0, width: 72, height: 72).fill(using: .sourceAtop); w.unlockFocus(); w.draw(in: q); NSGraphicsContext.restoreGraphicsState() } else { m.draw(in: q) } }
            _ = text(note, .systemFont(ofSize: 13), NSColor(white: 0.55, alpha: 1), 18, 16); NSColor(white: 0.55, alpha: 1).setStroke(); let l = NSBezierPath(); l.move(to: NSPoint(x: x + 12, y: 34)); l.line(to: NSPoint(x: x + 12, y: 16)); l.line(to: NSPoint(x: x - 12, y: 16)); l.lineWidth = 1; l.stroke()
        }
    }
    /// The open menu, drawn with the same lines as the real one
    final class Sheet: NSView {
        let rows: [(NSAttributedString?, Bool, Bool)], w: CGFloat, pairs: [Int: (String, String)], half: CGFloat; init(_ r: [(NSAttributedString?, Bool, Bool)], _ w: CGFloat, _ p: [Int: (String, String)], _ h: CGFloat) { rows = r; self.w = w; pairs = p; half = h; super.init(frame: NSRect(x: 0, y: 0, width: w + 44, height: CGFloat(r.reduce(0) { $0 + ($1.0 == nil ? 11 : 22) }) + 12)) }; required init?(coder: NSCoder) { nil }
        override func draw(_ r: NSRect) {
            let b = bounds.insetBy(dx: 0.5, dy: 0.5), s = NSBezierPath(roundedRect: b, xRadius: 9, yRadius: 9); NSColor(white: 0.145, alpha: 1).setFill(); s.fill(); NSColor(white: 1, alpha: 0.2).setStroke(); s.stroke(); var y = bounds.maxY - 6
            for (n, (t, on, more)) in rows.enumerated() {
                guard let t else { y -= 11; NSColor(white: 1, alpha: 0.16).setFill(); NSRect(x: 12, y: y + 5, width: bounds.width - 24, height: 1).fill(); continue }
                y -= 22; t.draw(with: NSRect(x: 24, y: y + 6, width: w + 2, height: 20), options: []); if let p = pairs[n] { Dial.draw(p, half: half, edge: 24 + w + Dial.pad, y: y, height: 22, color: .secondaryLabelColor, line: NSColor(white: 1, alpha: 0.16)) }
                for (show, n, x) in [(on, "checkmark", CGFloat(9)), (more, "chevron.right", w + 16)] where show { if let m = NSImage(systemSymbolName: n, accessibilityDescription: nil)?.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold).applying(.init(paletteColors: [.white]))) { m.draw(at: NSPoint(x: x, y: y + 11 - m.size.height / 2), from: .zero, operation: .sourceOver, fraction: 1) } }
            }
        }
    }
    if let b = try? Buttons(Data(contentsOf: defaultsURL)) {
        let dial = b.modes.map { ($0.label, "") }, pairs = b.modes.map { ($0.left.text, $0.right.text) }, half = Dial.half(pairs), w = max(columnWidth([("Remote connected", "charging 100%")]), (dial.map { ($0.0 as NSString).size(withAttributes: [.font: Row.font]).width }.max() ?? 0).rounded(.up) + Row.gap + 2 * half - 2 * Dial.pad); func one(_ s: String) -> NSAttributedString { columns(s, "", width: w) }
        save(Sheet([(columns("Remote connected", "99%", width: w, dim: true), false, false), (nil, false, false), (columns("Dial", "", width: w, dim: true), false, false)] + dial.enumerated().map { (columns($1.0, $1.1, width: w), $0 == 0, false) } + [(nil, false, false), (one("Buttons"), false, true), (one("Edit buttons…"), false, false), (one("Show settings folder"), false, false), (nil, false, false), (one("Pause"), false, false), (one("Launch at login"), true, false), (one("Quit"), false, false)], w, Dictionary(uniqueKeysWithValues: ([Dial.head] + pairs).enumerated().map { ($0 + 2, $1) }), half), "menu.png")
    }
    save(Bar(menuIcon, "Usual"), "bar-usual.png"); save(Bar(orangeIcon, "Battery at 20% or less"), "bar-low.png"); exit(0)
}
let delegate = App(); app.delegate = delegate; app.setActivationPolicy(.accessory); app.run()
