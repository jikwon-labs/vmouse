// AI 가 준 값을 한 곳에서 다듬고 거른다. 뜻이 분명하면 맞는 모양으로 바꾸고, 모르는 값은 아무것도 하기 전에 거절한다.
// 예전에는 모르는 값을 조용히 기본값으로 바꿔서, 우클릭하라는 요청이 왼쪽 클릭이 되기도 했다.
import Cocoa

enum Args {
    private static let numbers: Set = ["window_id", "element", "from_element", "to_element", "x", "y", "dx", "dy", "count", "limit", "duration_ms", "timeout", "last", "days"]

    static func tidy(_ name: String, _ raw: [String: Any]) throws -> [String: Any] {
        var a = raw.filter { !($0.value is NSNull) }
        for (k, v) in a where numbers.contains(k) { a[k] = try number(k, v) }
        if let v = a["button"] {
            guard let s = (v as? String)?.lowercased(), Button(rawValue: s) != nil else { throw VMError("button must be left, right or middle; nothing was done") }; a["button"] = s
        }
        if let v = a["modifiers"] {
            guard let l = v as? [String] ?? (v as? String).map({ $0.split { "+, ".contains($0) }.map(String.init) }) else { throw VMError("modifiers must be a list of cmd, shift, alt, ctrl; nothing was done") }
            _ = try flags(l); a["modifiers"] = l
        }
        if let s = a["replace"] as? String { a["replace"] = s.lowercased() == "true" }
        if name == "type", let n = a["text"] as? NSNumber { a["text"] = n.stringValue }
        if name == "key", let v = a["key"] {
            guard let s = v as? String ?? (v as? NSNumber)?.stringValue else { throw VMError("key must be text, for example enter or s; nothing was done") }
            let k = try Keys.parse(s, a["modifiers"] as? [String] ?? []); a["key"] = k.key; a["modifiers"] = k.mods
        }
        if name == "steps", let l = a["steps"] as? [[String: Any]] {
            a["steps"] = try l.enumerated().map { i, s in
                do { let kind = s["action"] as? String ?? "", t = try tidy(kind, s); try need(kind, t); return t }
                catch { let e = "\(error)".replacingOccurrences(of: "; nothing was done", with: ""); throw VMError("step \(i + 1): \(e); nothing was done") }
            }
        } else { try need(name, a) }
        return a
    }
    /// 숫자를 글자로 적어도 받는다. 터무니없이 큰 수는 정수로 바꾸다가 프로그램이 죽으므로 여기서 거른다.
    private static func number(_ k: String, _ v: Any) throws -> NSNumber {
        let n: NSNumber? = v is String ? Double((v as! String).trimmingCharacters(in: CharacterSet(charactersIn: "[] "))).map { NSNumber(value: $0) } : CFGetTypeID(v as CFTypeRef) == CFBooleanGetTypeID() ? nil : v as? NSNumber
        guard let n, n.doubleValue.isFinite, abs(n.doubleValue) <= Double(UInt32.max) else { throw VMError("\(k) must be a number in a normal range; nothing was done") }
        return n
    }
    /// 동작마다 꼭 있어야 하는 값. 묶음의 세 번째 동작이 잘못됐다고 두 번째까지 하고 멈추는 일이 없게 먼저 본다.
    private static func need(_ name: String, _ a: [String: Any]) throws {
        func has(_ k: String) -> Bool { if let s = a[k] as? String { return !s.isEmpty }; if let l = a[k] as? [Any] { return !l.isEmpty }; return a[k] != nil }
        let spot = has("element") || has("find") || (has("x") && has("y"))
        switch name {
        case "click": guard spot || has("names") || has("menu") else { throw VMError("click needs element, find, names, menu, or x and y; nothing was done") }
        case "scroll":
            guard spot else { throw VMError("scroll needs element, find, or x and y; nothing was done") }
            guard [a["dx"], a["dy"]].contains(where: { ($0 as? NSNumber)?.doubleValue ?? 0 != 0 }) else { throw VMError("scroll needs dy or dx; negative dy scrolls down; nothing was done") }
        case "drag": guard has("path") || (has("from_element") && has("to_element")) else { throw VMError("drag needs from_element and to_element, or path; nothing was done") }
        case "type": guard a["text"] is String else { throw VMError("type needs text; nothing was done") }
        case "key": guard has("key") else { throw VMError("key needs key; nothing was done") }
        case "wait": guard has("text") else { throw VMError("wait needs text; nothing was done") }
        default: break
        }
    }
}

extension Keys {
    private static let names = ["arrowleft": "left", "arrowright": "right", "arrowup": "up", "arrowdown": "down", "leftarrow": "left", "rightarrow": "right", "uparrow": "up", "downarrow": "down", "pgup": "pageup", "pgdn": "pagedown", "del": "delete", "spacebar": "space", "plus": "+", "minus": "-"]
    /// ⇧ 를 누르고 쳐야 나오는 글자. 앱의 메뉴는 이런 글자를 그대로 단축키로 적어 둔다(도움말 ⌘?, 다음 탭 ⌘}).
    static let shifted: [String: String] = ["+": "=", "?": "/", "{": "[", "}": "]", ":": ";", "\"": "'", "<": ",", ">": ".", "_": "-", "|": "\\", "~": "`", "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0"]
    private static let mods = ["cmd": "cmd", "command": "cmd", "meta": "cmd", "super": "cmd", "shift": "shift", "alt": "alt", "option": "alt", "opt": "alt", "ctrl": "ctrl", "control": "ctrl"]
    /// "cmd+s" 처럼 한 덩어리로 적은 것도 키와 보조키로 나눈다. read 가 단축키를 이 모양으로 알려 준다.
    static func parse(_ raw: String, _ given: [String]) throws -> (key: String, mods: [String]) {
        var k = raw.trimmingCharacters(in: .whitespaces).lowercased(), m = given
        func add(_ s: String) { if !m.contains(where: { mods[$0.lowercased()] == s }) { m.append(s) } }
        for (sign, s) in [("⌘", "cmd"), ("⇧", "shift"), ("⌥", "alt"), ("⌃", "ctrl")] where k.count > 1 && k.contains(sign) { k = k.replacingOccurrences(of: sign, with: ""); add(s) }
        while k.count > 1, let i = k.firstIndex(of: "+"), i != k.startIndex, let s = mods[String(k[..<i])] { add(s); k = String(k[k.index(after: i)...]) }
        k = names[k] ?? names[k.replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "")] ?? (codes[k.replacingOccurrences(of: "_", with: "")] != nil && k.count > 1 ? k.replacingOccurrences(of: "_", with: "") : k)
        if let base = shifted[k] { k = base; add("shift") }
        guard codes[k] != nil else { throw VMError("unknown key \"\(raw)\"; nothing was done") }
        return (k, m)
    }
}
