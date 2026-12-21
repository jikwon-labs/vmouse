// 앱마다 다른 규칙, 한 일 기록, 저장해 두고 다시 하는 작업. 모두 이 맥의 ~/Library/Application Support/vmouse 에만 둔다.
import Cocoa

enum Store {
    static let dir: URL = {
        #if TESTING
        if let p = ProcessInfo.processInfo.environment["VMOUSE_DATA"] { return URL(fileURLWithPath: p) }   // 시험이 실제 기록과 규칙을 건드리지 않게 한다
        #endif
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/vmouse")
    }()
    static func folder(_ sub: String = "") throws -> URL {
        let u = sub.isEmpty ? dir : dir.appendingPathComponent(sub)
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]); return u
    }
    static func save(_ o: Any, _ u: URL) throws {
        try JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]).write(to: u, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: u.path)
    }
}

// MARK: - 앱마다 다른 규칙

/// 기본보다 엄격하게만 정할 수 있다. 위험한 버튼을 안 묻게 하는 규칙은 없다.
enum Level: String, CaseIterable {
    case normal = "default", ask, look, block
    var ko: String { switch self { case .normal: return "기본"; case .ask: return "묻기"; case .look: return "보기만"; case .block: return "금지" } }
    var rank: Int { Self.allCases.firstIndex(of: self)! }
    init?(any s: String) { guard let l = Self.allCases.first(where: { $0.rawValue == s.lowercased() || $0.ko == s }) else { return nil }; self = l }
}
enum Rules {
    private static var file: URL { Store.dir.appendingPathComponent("rules.json") }
    /// 파일이 깨졌으면 규칙이 없는 셈 치지 않고 멈춘다.
    static func all() throws -> [String: (app: String, level: Level)] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [:] }
        guard let d = try? Data(contentsOf: file), let j = try? JSONSerialization.jsonObject(with: d) as? [String: [String: String]] else { throw VMError("the app rules file is broken, so nothing was done. Tell the user to fix or delete \(file.path)") }
        return try j.mapValues { v in
            guard let l = Level(any: v["rule"] ?? "") else { throw VMError("the app rules file has an unknown rule \"\(v["rule"] ?? "")\", so nothing was done. Tell the user to fix \(file.path)") }
            return (v["app"] ?? "", l)
        }
    }
    static func level(id: String?, name: String) throws -> Level {
        let r = try all(); if let id, let l = r[id] { return l.level }
        return r.values.first { !$0.app.isEmpty && $0.app.compare(name, options: .caseInsensitive) == .orderedSame }?.level ?? .normal
    }
    static func level(_ w: Win) throws -> Level { try level(id: NSRunningApplication(processIdentifier: w.pid)?.bundleIdentifier, name: w.app) }
    static func set(_ id: String, _ app: String, _ l: Level) throws {
        var r = try all().mapValues { ["app": $0.app, "rule": $0.level.rawValue] }
        r[id] = l == .normal ? nil : ["app": app, "rule": l.rawValue]
        _ = try Store.folder(); try Store.save(r, file)
    }
    static func blocked(_ app: String) -> VMError { VMError("The user does not allow vmouse in \(app). Nothing was done. Do not reach this app another way; tell the user.") }
    static func text() throws -> String {
        let r = try all(); if r.isEmpty { return "앱 규칙이 없습니다. 모든 앱이 기본(위험한 버튼만 묻기)입니다." }
        return r.sorted { $0.value.app < $1.value.app }.map { "\($0.value.app.isEmpty ? $0.key : $0.value.app): \($0.value.level.ko)" }.joined(separator: "\n")
    }
}

// MARK: - 한 일 기록

/// 하루에 파일 하나. 입력한 글과 창 제목은 남기지 않는다.
enum Journal {
    static var by = "명령줄", routine: String?, asked: [[String: Any]] = [], stopped: Int?
    private static func stamp(_ f: String, _ d: Date = Date()) -> String { let x = DateFormatter(); x.locale = Locale(identifier: "en_US_POSIX"); x.dateFormat = f; return x.string(from: d) }

    /// 누르거나 입력하는 일을 사람이 읽을 말로 바꾼다. 스크롤과 기다리기는 nil.
    static func phrase(_ kind: String, _ s: [String: Any], _ n: Int = 40) -> String? {
        func q(_ t: String) -> String { "'\(Risk.gist(t.split(whereSeparator: \.isNewline).joined(separator: " "), n))'" }
        func el(_ k: String) -> String? { (s[k] as? NSNumber).flatMap { Access.known($0.intValue)?.name }.flatMap { $0.isEmpty ? nil : $0 } }
        let row = (s["near"] as? String).flatMap { $0.isEmpty || s["element"] != nil ? nil : q($0) + " 줄의 " } ?? ""
        let name = el("element") ?? (s["find"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        switch kind {
        case "click":
            if let m = s["menu"] as? [Any] { return "메뉴 " + q(m.map { "\($0)" }.joined(separator: " > ")) + " 고르기" }
            if let l = s["names"] as? [Any] { let k = n < 40 ? 2 : 20; return row + l.prefix(k).map { q("\($0)") }.joined(separator: ", ") + (l.count > k ? " 외 \(l.count - k)개" : "") + " 누르기" }
            let how = s["button"] as? String == "right" ? "우클릭" : ((s["count"] as? NSNumber)?.intValue ?? 1) > 1 ? "더블클릭" : "누르기"
            return row + (name.map(q) ?? "(\((s["x"] as? NSNumber)?.intValue ?? 0), \((s["y"] as? NSNumber)?.intValue ?? 0))") + " " + how
        case "type": return (name.map { row + q($0) + "에 " } ?? "") + "글자 \((s["text"] as? String)?.count ?? 0)개 입력"
        case "key": return Keys.label(s["key"] as? String ?? "", (try? flags(s["modifiers"] as? [String] ?? [])) ?? []) + (((s["count"] as? NSNumber)?.intValue ?? 1) > 1 ? " \(s["count"]!)번" : "") + " 누르기"
        case "move": return row + (name.map(q) ?? "(\((s["x"] as? NSNumber)?.intValue ?? 0), \((s["y"] as? NSNumber)?.intValue ?? 0))") + " 위에 올리기"
        case "drag": if let a = el("from_element") ?? s["from"] as? String, let b = el("to_element") ?? s["to"] as? String { return q(a) + "에서 " + q(b) + "까지 끌기" }; return "끌기"
        default: return nil
        }
    }
    static func phrases(_ name: String, _ a: [String: Any], _ n: Int = 40) -> [String] {
        name == "steps" ? (a["steps"] as? [[String: Any]] ?? []).compactMap { phrase($0["action"] as? String ?? "", $0, n) } : [phrase(name, a, n)].compactMap { $0 }
    }
    private static func why(_ e: String) -> String {
        if e.contains("user denied") { return "거절하셔서 하지 않음" }
        if e.contains("did not answer") { return "답이 없어 하지 않음" }
        if e.contains("does not allow vmouse") || e.contains("only lets vmouse look") { return "앱 규칙으로 막음" }
        if e.contains("cancelled") { return "취소됨" }
        if e.contains("user is typing") { return "타이핑 중이셔서 하지 않음" }
        return "멈춤: " + e.split(separator: "\n").first.map { String($0.prefix(160)) }!
    }
    /// 기록하지 못하면 false. 기록이 안 된다고 하던 일을 막지는 않는다.
    static func add(app: String, did: [String], error: String?) -> Bool {
        defer { asked = []; stopped = nil }
        guard !did.isEmpty || !asked.isEmpty else { return true }
        var e: [String: Any] = ["t": stamp("HH:mm:ss"), "by": by, "app": app, "did": did]
        if let error { e["error"] = why(error); if let stopped { e["at"] = stopped } }
        if let routine { e["routine"] = routine }; if !asked.isEmpty { e["asked"] = asked }
        guard let d = try? JSONSerialization.data(withJSONObject: e, options: [.sortedKeys, .withoutEscapingSlashes]), let u = try? Store.folder("log").appendingPathComponent(stamp("yyyy-MM-dd") + ".jsonl") else { return false }
        let fd = open(u.path, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0o600); guard fd >= 0 else { return false }; defer { close(fd) }
        return (d + [10]).withUnsafeBytes { write(fd, $0.baseAddress!, $0.count) == $0.count }
    }
    private static func files() -> [URL] { ((try? FileManager.default.contentsOfDirectory(at: Store.dir.appendingPathComponent("log"), includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "jsonl" }.sorted { $0.path < $1.path } }
    /// 30일이 지난 기록은 지운다.
    static func prune() { let old = stamp("yyyy-MM-dd", Date().addingTimeInterval(-30 * 86400)); for f in files() where f.deletingPathExtension().lastPathComponent < old { try? FileManager.default.removeItem(at: f) } }
    static func text(days: Int, app: String) -> String {
        let from = stamp("yyyy-MM-dd", Date().addingTimeInterval(-Double(max(1, days) - 1) * 86400)); var out: [String] = [], bad = 0
        for f in files() where f.deletingPathExtension().lastPathComponent >= from {
            for l in ((try? String(contentsOf: f, encoding: .utf8)) ?? "").split(separator: "\n") {
                guard let e = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: Any], let name = e["app"] as? String else { bad += 1; continue }
                guard app.isEmpty || name.localizedCaseInsensitiveContains(app) else { continue }
                var s = "\(f.deletingPathExtension().lastPathComponent) \(e["t"] ?? "") \(name) (\(e["by"] ?? "")\((e["routine"] as? String).map { ", 저장한 작업 \"\($0)\"" } ?? "")): " + (e["did"] as? [String] ?? []).joined(separator: ", ")
                if let w = e["error"] as? String { s += " / " + ((e["at"] as? NSNumber).map { "\($0)번째에서 " } ?? "") + w }
                for q in e["asked"] as? [[String: Any]] ?? [] { s += " / \(q["q"] ?? "") → \(q["a"] ?? "")" }
                out.append(s)
            }
        }
        let cut = out.count - 200
        return (out.isEmpty ? "기록이 없습니다." : (cut > 0 ? "앞의 \(cut)개는 줄였습니다.\n" : "") + out.suffix(200).joined(separator: "\n")) + (bad > 0 ? "\n읽지 못한 줄 \(bad)개" : "")
    }
}

// MARK: - 저장해 두고 다시 하기

/// 작업 하나는 앱별 묶음의 목록이다. 묶음은 steps 한 번과 같다. 번호와 좌표는 다음에 달라지므로 이름만 저장한다.
enum Routine {
    /// 이번 세션에서 성공한 동작. block 이 없으면 그대로 다시 할 수 없는 이유를 적는다.
    static var recent: [(block: [String: Any]?, why: String)] = []
    static let keys: Set = ["action", "find", "near", "names", "role", "menu", "button", "count", "modifiers", "text", "replace", "key", "dx", "dy", "timeout", "gone", "ask"]

    static func remember(_ name: String, _ a: [String: Any], _ w: Win) -> (block: [String: Any]?, why: String) {
        var steps = name == "steps" ? a["steps"] as? [[String: Any]] ?? [] : [a.merging(["action": name]) { $1 }]
        for i in steps.indices {
            let s = steps[i], n = "step \(i + 1) "
            if s["action"] as? String == "drag" { return (nil, n + "is a drag") }
            if let id = (s["window_id"] as? NSNumber)?.uint32Value, id != w.id, name == "steps" { return (nil, n + "uses another window") }
            if let e = s["element"] as? NSNumber {
                guard let k = Access.known(e.intValue) else { return (nil, n + "uses a control without a name") }
                steps[i]["find"] = k.name; steps[i]["role"] = k.role; steps[i]["near"] = nil
                switch Access.again(e.intValue) { case .alone: break; case .near(let t): steps[i]["near"] = t; case .no(let why): return (nil, n + why) }
            } else if s["x"] != nil, s["find"] == nil { return (nil, n + "uses x and y") }
            steps[i] = steps[i].filter { keys.contains($0.key) }
        }
        guard w.layer == 0 else { return (nil, "it acts on a menu that was already open; do the opening click and this one in one steps call") }
        var b: [String: Any] = ["app": w.app, "steps": steps]; if let r = a["then_read"] as? String { b["then_read"] = r }
        return (b, "")
    }
    private static func url(_ name: String) throws -> URL {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...40).contains(n.count), !n.hasPrefix("."), n.rangeOfCharacter(from: CharacterSet(charactersIn: "/:\\").union(.controlCharacters)) == nil else { throw VMError("the routine name must be 1 to 40 characters without / : \\") }
        return try Store.folder("routines").appendingPathComponent(n.precomposedStringWithCanonicalMapping + ".json")
    }
    /// 글자가 든 곳마다 바꾼다. 동작 종류 같은 정해진 값은 건드리지 않는다.
    static func map(_ v: Any, _ f: (String) -> String) -> Any {
        if let s = v as? String { return f(s) }
        if let l = v as? [Any] { return l.map { map($0, f) } }
        if let d = v as? [String: Any] { return Dictionary(uniqueKeysWithValues: d.map { ($0, ["action", "role", "button", "modifiers", "key", "app", "site"].contains($0) ? $1 : map($1, f)) }) }
        return v
    }
    private static func holes(_ v: Any) -> Set<String> {
        var out: Set<String> = []
        _ = map(v) { s in var r = s[...]; while let a = r.range(of: "{{"), let b = r[a.upperBound...].range(of: "}}") { out.insert(String(r[a.upperBound..<b.lowerBound])); r = r[b.upperBound...] }; return s }
        return out
    }
    static func save(_ name: String, blocks given: [[String: Any]]?, last: Int, inputs: [String: String], expect: String?) throws -> String {
        let u = try url(name); var blocks: [[String: Any]]
        if let given {
            blocks = given; guard (1...20).contains(blocks.count) else { throw VMError("blocks must be a list of 1 to 20") }
            for (i, b) in blocks.enumerated() {
                guard let app = b["app"] as? String, !app.isEmpty, let l = b["steps"] as? [[String: Any]], (1...40).contains(l.count) else { throw VMError("block \(i + 1) needs app and 1 to 40 steps") }
                for (k, s) in l.enumerated() { if let x = s.keys.first(where: { !keys.contains($0) }) { throw VMError("block \(i + 1) step \(k + 1) has \(x); a routine can only use names: \(keys.sorted().joined(separator: ", "))") }
                    guard ["click", "type", "key", "scroll", "wait"].contains(s["action"] as? String ?? "") else { throw VMError("block \(i + 1) step \(k + 1): action must be click, type, key, scroll or wait") } }
            }
        } else {
            guard last >= 1, last <= recent.count else { throw VMError(recent.isEmpty ? "nothing has been done yet in this session; do the task once, or give blocks" : "only \(recent.count) actions were done in this session") }
            let l = recent.suffix(last); if let bad = l.first(where: { $0.block == nil }) { throw VMError("this cannot be repeated by name: \(bad.why). Do the task again with find or names, or give blocks") }
            blocks = l.map { $0.block! }
        }
        var root: [String: Any] = ["blocks": blocks]; if let expect, !expect.isEmpty { root["expect"] = expect }
        for (k, v) in inputs {
            guard !v.isEmpty, !k.isEmpty, !k.contains("{"), !k.contains("}") else { throw VMError("inputs needs a name and the text used this time") }
            var hit = false; root = map(root) { if $0.contains(v) { hit = true }; return $0.replacingOccurrences(of: v, with: "{{\(k)}}") } as! [String: Any]
            guard hit || holes(root).contains(k) else { throw VMError("\"\(v)\" was not used in these steps, so it cannot become the input \"\(k)\"") }
        }
        let old = FileManager.default.fileExists(atPath: u.path), need = holes(root).sorted(); try Store.save(root, u)
        return (old ? "replaced" : "saved") + " the routine \"\(name)\" with \(blocks.reduce(0) { $0 + ($1["steps"] as! [Any]).count }) steps" + (need.isEmpty ? "" : ", inputs: " + need.joined(separator: ", "))
            + (given == nil ? "" : ". It has not been tried yet; run it once to check") + ". The user can also run it without an AI: vmouse run \"\(name)\"" + need.map { " \($0)=..." }.joined()
    }
    static func load(_ name: String, _ inputs: [String: String]) throws -> (blocks: [[String: Any]], expect: String?) {
        let u = try url(name); guard FileManager.default.fileExists(atPath: u.path) else { throw VMError("no routine named \"\(name)\". " + list()) }
        guard let d = try? Data(contentsOf: u), let r = try? JSONSerialization.jsonObject(with: d) as? [String: Any], r["blocks"] is [[String: Any]] else { throw VMError("the routine file is broken: \(u.path)") }
        let need = holes(r), miss = need.subtracting(inputs.keys).sorted(), extra = Set(inputs.keys).subtracting(need).sorted()
        guard miss.isEmpty, extra.isEmpty else { throw VMError("nothing was done. " + (miss.isEmpty ? "" : "missing inputs: \(miss.joined(separator: ", ")). ") + (extra.isEmpty ? "" : "unknown inputs: \(extra.joined(separator: ", "))")) }
        let x = map(r) { s in   // 한 번에 훑어 바꾼다. 넣은 글 안의 {{ }} 는 다시 바꾸지 않는다
            var out = "", rest = s[...]
            while let a = rest.range(of: "{{"), let b = rest[a.upperBound...].range(of: "}}") { out += rest[..<a.lowerBound] + (inputs[String(rest[a.upperBound..<b.lowerBound])] ?? ""); rest = rest[b.upperBound...] }
            return out + rest
        } as! [String: Any]
        return (x["blocks"] as! [[String: Any]], x["expect"] as? String)
    }
    static func list() -> String {
        let fs = ((try? FileManager.default.contentsOfDirectory(at: Store.dir.appendingPathComponent("routines"), includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" }.sorted { $0.path < $1.path }
        if fs.isEmpty { return "저장한 작업이 없습니다." }
        return "저장한 작업:\n" + fs.map { f in
            let n = f.deletingPathExtension().lastPathComponent.precomposedStringWithCanonicalMapping
            guard let d = try? Data(contentsOf: f), let r = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let b = r["blocks"] as? [[String: Any]] else { return "\(n): 파일이 깨졌습니다" }
            let need = holes(r).sorted(); return "\(n): " + b.map { "\($0["app"] ?? "")에서 " + Journal.phrases("steps", $0, 20).prefix(6).joined(separator: ", ") }.joined(separator: " / ") + (need.isEmpty ? "" : " (넣을 값: \(need.joined(separator: ", ")))")
        }.joined(separator: "\n")
    }
    static func delete(_ name: String) throws -> String {
        let u = try url(name); guard FileManager.default.fileExists(atPath: u.path) else { throw VMError("no routine named \"\(name)\". " + list()) }
        try FileManager.default.trashItem(at: u, resultingItemURL: nil); return "moved the routine \"\(name)\" to the Trash"
    }
}
