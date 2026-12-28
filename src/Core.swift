// Everything that can be checked without the remote: signals of the ACK05, the key names of buttons.json, and the events for macOS.
// The signals are described in docs/DEVICE.md.
import AppKit

enum Signal: Equatable { case down(String), up(String), left, right, center }

struct Decoder {
    private static let keys: [(UInt8, UInt8, String)] = [(0x01, 0x12, "K1"), (0x01, 0x11, "K2"), (0x00, 0x3E, "K3"), (0x02, 0x00, "K4"), (0x01, 0x00, "K5"), (0x04, 0x00, "K6"),
        (0x01, 0x16, "K7"), (0x01, 0x1D, "K8"), (0x00, 0x2C, "K9"), (0x03, 0x1D, "K10"), (0x01, 0x56, "LEFT"), (0x01, 0x57, "RIGHT")]
    private var held: String?, centerAt: Double?
    /// The centre sends "nothing is pressed" twice, on press and on release: the second one within this time belongs to the first
    static let centerPair = 1.2
    mutating func reset() -> [Signal] { defer { held = nil; centerAt = nil }; return release() }
    private func release() -> [Signal] { if let h = held, h.hasPrefix("K") { return [.up(h)] }; return [] }
    mutating func feed(_ r: [UInt8], at t: Double) -> [Signal] {
        guard r.count >= 3, r[0] == 6 else { return [] }
        if r.dropFirst().allSatisfy({ $0 == 0 }) {
            if held != nil { defer { held = nil }; return release() }
            if let c = centerAt, t - c < Decoder.centerPair { centerAt = nil; return [] }
            centerAt = t; return [.center]
        }
        centerAt = nil
        let name = r.dropFirst(3).allSatisfy { $0 == 0 } ? Decoder.keys.first { $0.0 == r[1] && $0.1 == r[2] }?.2 : nil
        if name != nil && name == held && name!.hasPrefix("K") { return [] }
        var out = release(); held = name ?? "?"
        switch name { case "LEFT": out.append(.left); case "RIGHT": out.append(.right); case .some(let k): out.append(.down(k)); case nil: break }
        return out
    }
}

/// What a button does: "ctrl+opt+3", a modifier alone ("shift"), or a media key ("volumeup").
/// Key names are places on a US keyboard, so they work in any layout.
struct Action: Equatable {
    let code: CGKeyCode?, flags: CGEventFlags, media: Int?, text: String
    static let mods: [String: CGEventFlags] = ["ctrl": .maskControl, "opt": .maskAlternate, "alt": .maskAlternate, "shift": .maskShift, "cmd": .maskCommand]
    /// NX_KEYTYPE_* from IOKit/hidsystem/ev_keymap.h
    static let mediaKeys: [String: Int] = ["volumeup": 0, "volumedown": 1, "brightnessup": 2, "brightnessdown": 3, "mute": 7, "playpause": 16, "next": 17, "previous": 18]
    /// How the menu writes them
    static let mediaNames = ["volumeup": "vol +", "volumedown": "vol −", "brightnessup": "light +", "brightnessdown": "light −", "playpause": "play", "previous": "prev"]
    static let codes: [String: CGKeyCode] = ["a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29,
        "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50, "delete": 51, "escape": 53,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111, "home": 115, "end": 119, "pageup": 116, "pagedown": 121, "forwarddelete": 117, "left": 123, "right": 124, "down": 125, "up": 126]
    init(_ s: String) throws {
        let p = s.lowercased().split(separator: "+", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        if p.count == 1, let m = Action.mediaKeys[p[0]] { code = nil; flags = []; media = m; text = Action.mediaNames[p[0]] ?? p[0]; return }
        var f: CGEventFlags = [], c: CGKeyCode?
        for (i, n) in p.enumerated() {
            if let m = Action.mods[n] { f.insert(m) } else if i == p.count - 1, let k = Action.codes[n] { c = k } else { throw Problem(n.isEmpty ? "empty key name in \"\(s)\"" : "unknown key \"\(n)\" in \"\(s)\"") }
        }
        code = c; flags = f; media = nil; let last = c == nil ? "" : p.last!
        text = (f.contains(.maskControl) ? "⌃" : "") + (f.contains(.maskAlternate) ? "⌥" : "") + (f.contains(.maskShift) ? "⇧" : "") + (f.contains(.maskCommand) ? "⌘" : "") + (["return": "↩", "delete": "⌫", "escape": "⎋", "tab": "⇥", "space": "␣", "left": "←", "right": "→", "up": "↑", "down": "↓"][last] ?? last.uppercased())
    }
    /// Same order as on a real keyboard: modifiers go down first and come up last, so none of them stays stuck
    func events(down: Bool) -> [CGEvent] {
        if let media { return [Action.mediaEvent(media, down: down)].compactMap { $0 } }
        let held = Action.order.filter { flags.contains($0.flag) }; var on: CGEventFlags = down ? [] : flags, out: [CGEvent?] = []
        if !down { out.append(key(down: false)) }
        for m in down ? held : held.reversed() { if down { on.insert(m.flag) } else { on.remove(m.flag) }; let e = Action.make(m.code, down); e?.flags = on; out.append(e) }
        if down { out.append(key(down: true)) }
        return out.compactMap { $0 }
    }
    /// Auto-repeat while the button is held
    func again() -> [CGEvent] {
        if let media { return [Action.mediaEvent(media, down: true, again: true)].compactMap { $0 } }
        let e = key(down: true); e?.setIntegerValueField(.keyboardEventAutorepeat, value: 1); return e.map { [$0] } ?? []
    }
    private static let order: [(flag: CGEventFlags, code: CGKeyCode)] = [(.maskControl, 59), (.maskAlternate, 58), (.maskShift, 56), (.maskCommand, 55)]
    private static func make(_ code: CGKeyCode, _ down: Bool) -> CGEvent? { CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) }
    private func key(down: Bool) -> CGEvent? { guard let code else { return nil }; let e = Action.make(code, down); if let e { e.flags = e.flags.intersection([.maskSecondaryFn, .maskNumericPad]).union(flags) }; return e }
    /// Volume, brightness and playback keys are "system defined" events of subtype 8 (NX_SUBTYPE_AUX_CONTROL_BUTTONS)
    private static func mediaEvent(_ key: Int, down: Bool, again: Bool = false) -> CGEvent? {
        let state = down ? 0xA : 0xB
        return NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)), timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: key << 16 | state << 8 | (again ? 1 : 0), data2: -1)?.cgEvent
    }
}
struct Problem: Error { let text: String; init(_ t: String) { text = t } }

struct Buttons {
    struct Key { let label: String, action: Action, again: Bool }
    struct Mode { let label: String, left: Action, right: Action }
    let keys: [String: Key], modes: [Mode]
    static let names = (1...10).map { "K\($0)" }
    init(_ data: Data) throws {
        struct K: Decodable { let label: String?, keys: String; let `repeat`: Bool? }
        struct M: Decodable { let label, left, right: String }
        struct F: Decodable { let K1, K2, K3, K4, K5, K6, K7, K8, K9, K10: K?; let dial: [M] }
        guard let top = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Problem("not valid JSON, look for a missing or extra comma or quote") }
        if let odd = top.keys.sorted().first(where: { $0 != "dial" && !Buttons.names.contains($0) }) { throw Problem("unknown button \"\(odd)\", use K1 to K10 and dial") }
        let f: F; do { f = try JSONDecoder().decode(F.self, from: data) } catch { throw Problem("every button needs \"keys\", every dial mode needs \"label\", \"left\" and \"right\"") }
        var k: [String: Key] = [:]
        for (n, v) in [("K1", f.K1), ("K2", f.K2), ("K3", f.K3), ("K4", f.K4), ("K5", f.K5), ("K6", f.K6), ("K7", f.K7), ("K8", f.K8), ("K9", f.K9), ("K10", f.K10)] { if let v { k[n] = Key(label: v.label ?? n, action: try Action(v.keys), again: v.repeat ?? false) } }
        guard !f.dial.isEmpty else { throw Problem("the dial needs at least one mode") }
        keys = k; modes = try f.dial.map { Mode(label: $0.label, left: try Action($0.left), right: try Action($0.right)) }
    }
}

/// Battery message of the remote: 02 F2 01, percent, 1 while it charges
func battery(_ r: [UInt8]) -> (level: Int, charging: Bool)? { r.count > 4 && r[0] == 2 && r[1] == 0xF2 && r[3] <= 100 ? (Int(r[3]), r[4] != 0) : nil }

func selftest(_ buttons: URL) -> Bool {
    var ok = true; func check(_ what: String, _ good: Bool) { if !good { ok = false; print("FAIL \(what)") } }
    let none: [UInt8] = [6, 0, 0, 0, 0, 0, 0, 0]; func r(_ m: UInt8, _ c: UInt8, _ x: UInt8 = 0) -> [UInt8] { [6, m, c, x, 0, 0, 0, 0] }
    func run(_ s: [(Double, [UInt8])]) -> [Signal] { var d = Decoder(); return s.flatMap { d.feed($0.1, at: $0.0) } }
    check("key", run([(0, r(1, 0x12)), (0.1, none)]) == [.down("K1"), .up("K1")])
    check("same report again", run([(0, r(0, 0x2C)), (0.05, r(0, 0x2C)), (0.1, none)]) == [.down("K9"), .up("K9")])
    check("dial", run([(0, r(1, 0x57)), (0.01, none), (0.03, r(1, 0x57)), (0.04, none), (0.06, r(1, 0x56)), (0.07, none)]) == [.right, .right, .left])
    check("dial without gaps", run([(0, r(1, 0x57)), (0.03, r(1, 0x57)), (0.04, none)]) == [.right, .right])
    check("centre once", run([(0, none), (0.15, none)]) == [.center]); check("centre twice", run([(0, none), (0.15, none), (0.4, none), (0.55, none)]) == [.center, .center])
    check("centre after a lost release", run([(0, none), (5, none), (5.1, none)]) == [.center, .center]); check("centre right after a key", run([(0, r(1, 0x12)), (0.1, none), (0.2, none), (0.3, none)]) == [.down("K1"), .up("K1"), .center])
    check("roll over", run([(0, r(1, 0x12)), (0.1, r(1, 0x11)), (0.2, none)]) == [.down("K1"), .up("K1"), .down("K2"), .up("K2")]); check("two keys", run([(0, r(1, 0x12)), (0.1, r(1, 0x12, 0x11)), (0.2, none)]) == [.down("K1"), .up("K1")])
    check("other reports", run([(0, [2, 0xF0, 1]), (0, [6]), (0, [])]) == []); var d = Decoder(); _ = d.feed(r(0, 0x2C), at: 0); check("remote gone while a key is held", d.reset() == [.up("K9")] && d.reset() == [])
    let full = battery([2, 0xF2, 1, 99, 0, 0]), low = battery([2, 0xF2, 1, 7, 1, 0]); check("battery", full?.level == 99 && full?.charging == false && low?.level == 7 && low?.charging == true); check("not a battery", battery([2, 0xF0, 1, 9, 0]) == nil && battery([2, 0xF2, 1]) == nil && battery([2, 0xF2, 1, 200, 0]) == nil)
    for bad in ["", "+", "ctrl+", "meta+c", "ctrl+foo", "c+ctrl", "cmd+volumeup"] { check("bad keys \(bad)", (try? Action(bad)) == nil) }
    check("bad file", (try? Buttons(Data("{".utf8))) == nil); check("unknown button", (try? Buttons(Data("{\"k1\":{\"keys\":\"a\"},\"dial\":[{\"label\":\"a\",\"left\":\"a\",\"right\":\"b\"}]}".utf8))) == nil); check("no dial", (try? Buttons(Data("{\"dial\":[]}".utf8))) == nil)
    do { let b = try Buttons(Data(contentsOf: buttons)); check("ten keys", b.keys.count == 10)
        for c in b.keys.values.map(\.action).filter({ $0.code != nil }) + b.modes.flatMap({ [$0.left, $0.right] }).filter({ $0.code != nil }) {
            let d = c.events(down: true), u = c.events(down: false); check("press \(c.text)", d.last?.getIntegerValueField(.keyboardEventKeycode) == Int64(c.code!) && d.last!.type == .keyDown && d.last!.flags.contains(c.flags))
            check("release \(c.text)", u.first?.type == .keyUp && u.count == d.count && u.last!.flags.isDisjoint(with: [.maskControl, .maskAlternate, .maskShift, .maskCommand]) == (u.count > 1 || c.flags.isEmpty))
        }
        let sh = try Action("shift"); check("modifier alone", sh.events(down: true).map(\.type) == [.flagsChanged] && sh.events(down: true)[0].flags.contains(.maskShift) && !sh.events(down: false)[0].flags.contains(.maskShift) && sh.again().isEmpty)
        for (down, want) in [(true, 0x0A00), (false, 0x0B00)] { let e = try Action("volumedown").events(down: down).first.flatMap { NSEvent(cgEvent: $0) }; check("volume key, down \(down)", e?.type == .systemDefined && e?.subtype.rawValue == 8 && e?.data1 == 1 << 16 | want) }
        let e = try Action("ctrl+opt+3").events(down: true); check("modifiers first", e.map { $0.getIntegerValueField(.keyboardEventKeycode) } == [59, 58, 20] && e.map(\.type) == [.flagsChanged, .flagsChanged, .keyDown])
    } catch let p as Problem { check(p.text, false) } catch { check("\(error)", false) }
    print(ok ? "selftest ok" : "selftest failed"); return ok
}
