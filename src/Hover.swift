// 뒤에 있는 창에 호버를 건다.
//
// 앱이 마우스 이동을 호버(추적 영역)로 넘기는 조건은 하나다. 창 서버가 "커서가 이 창에 들어왔다" 는 이벤트를 보내 주어야 한다.
// AppKit 은 그 이벤트의 trackingNumber 가 창마다 창 서버가 매긴 영역 번호와 같을 때만 이동을 받기 시작한다
// (-[_NSTrackingAreaAKManager _routeEnterExitEvent:] 가 _structuralRegionID 와 비교한 뒤 _addMouseMovedListener: 를 부른다).
// 그 번호를 밖에서 읽는 함수는 없다. 대신 맞는 번호로 "들어옴" 을 보내면 그 창의 이벤트 마스크에 이동 비트가 켜지고,
// 그 마스크는 SLSGetWindowEventMask 로 밖에서 읽힌다(실측). 그래서 번호를 바꿔 가며 보내 보고 비트가 켜지는 곳을 찾는다.
// 번호는 앱마다 1000개 묶음으로 나오고(실측), 오래 켜 둔 앱일수록 아래쪽 묶음을 쓴다. 앱이 켜진 시각으로 자리를 짐작해 그 둘레부터 찾는다.
// 틀린 번호의 "들어옴" 은 AppKit 이 그냥 버린다. 한 번 찾은 범위는 저장해 두고 다음부터 바로 쓴다.
//
// 들어옴을 받은 뒤로 그 앱은 사용자의 실제 마우스 이동도 받는다. 사용자가 마우스를 움직이면 호버가 풀리므로,
// 호버를 걸어 둔 동안 그 앱으로 가는 다른 이동은 그 앱에만 거는 이벤트 탭으로 막는다.
// 웹 페이지(WebKit)는 창이 키 창일 때만 호버를 처리한다(WebFrame.cpp 의 isActive 검사). 그래서 앱에만 활성을 알리고 그 창을 앱 안의 키 창으로 만든다.
import Cocoa
import Darwin

enum Hover {
    private typealias GetMask = @convention(c) (UInt32, UInt32, UnsafeMutablePointer<UInt64>) -> Int32
    private static let getMask = Sky.sym("SLSGetWindowEventMask", GetMask.self)
    private static let entered: UInt32 = 8, exited: UInt32 = 9
    private static let chunk: Int64 = 512
    static var available: Bool { getMask != nil && Sky.mainConn != nil }

    /// 이 창이 이미 마우스 이동을 받고 있는지. 읽지 못하면 nil.
    static func follows(_ wid: UInt32) -> Bool? {
        guard let getMask, let c = Sky.mainConn?() else { return nil }
        var m: UInt64 = 0
        guard getMask(c, wid, &m) == 0 else { return nil }
        return m & (1 << 5) != 0
    }

    // MARK: 번호 찾기

    /// 이 창의 번호가 들어 있는 범위들. 저장해 둔 것이 있으면 그것을, 없으면 찾는다. sure 가 false 면 맞았는지 확인하지 못한 범위다.
    static func ids(for w: Win, budget: Int64 = 2_000_000, progress: (String) -> Void = { _ in }) throws -> (ids: [ClosedRange<Int64>], sure: Bool) {
        var book = Book.load()
        if let r = book.wins["\(w.id)"], r.pid == w.pid { return (r.ids, r.sure ?? true) }
        guard available else { throw VMError("hover needs a system function this macOS does not have; nothing was done") }
        let born = started(w.pid) ?? Date().timeIntervalSince1970
        if follows(w.id) == false {
            let found = try scan(w.id, w.pid, w.app, born, &book, budget, progress)
            book.wins["\(w.id)"] = .init(pid: w.pid, ids: found, sure: true); book.save()
            return (found, true)
        }
        // 이 창은 처음부터 모든 이동을 받아서 비트로 확인할 수 없다. 번호는 앱마다 묶음으로 나오므로,
        // 같은 앱의 다른 창에서 번호를 찾고 그 둘레를 통째로 쓴다
        let near: [Int64]
        if let known = book.apps[key(w.pid, born)], !known.isEmpty { near = known }
        else if let other = siblings(w).first(where: { follows($0) == false }) {
            let found = try scan(other, w.pid, w.app, born, &book, budget, progress)
            book.wins["\(other)"] = .init(pid: w.pid, ids: found, sure: true)
            near = [found[found.count / 2].lowerBound]
        } else {
            throw VMError("hover cannot be set up in this window: it already takes every mouse move, so vmouse cannot tell when it found the way in. Nothing was done; use click instead, or read to see what is there")
        }
        let wide = Array(Set(near.flatMap { c in (-6...6).map { c / chunk + Int64($0) } })).sorted().map { $0 * chunk...($0 * chunk + chunk - 1) }
        book.wins["\(w.id)"] = .init(pid: w.pid, ids: wide, sure: false); book.save()
        return (wide, false)
    }

    /// 같은 앱의 다른 창들. 화면에 없는 창도 넣는다.
    private static func siblings(_ w: Win) -> [UInt32] {
        let l = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        return l.compactMap { d in
            guard (d[kCGWindowOwnerPID as String] as? Int).map(pid_t.init) == w.pid, let n = (d[kCGWindowNumber as String] as? Int).map(UInt32.init), n != w.id else { return nil }
            return n
        }
    }

    /// 번호를 바꿔 가며 들어옴을 보내 비트가 켜지는 곳을 찾는다.
    private static func scan(_ wid: UInt32, _ pid: pid_t, _ app: String, _ born: Double, _ book: inout Book, _ budget: Int64, _ progress: (String) -> Void) throws -> [ClosedRange<Int64>] {
        let top = try newest()
        let guess = book.estimate(born, top: top)
        // 같은 앱에서 찾은 번호 둘레, 앱이 켜진 시각으로 짐작한 자리, 맨 위(최근에 받은 묶음)를 번갈아 훑는다
        var cursors: [Cursor] = book.apps[key(pid, born)].map { $0.flatMap { [Cursor(at: $0 / chunk, step: 1, limit: 3), Cursor(at: $0 / chunk - 1, step: -1, limit: 3)] } } ?? []
        cursors += [Cursor(at: guess / chunk, step: -1), Cursor(at: guess / chunk + 1, step: 1, below: top / chunk + 1), Cursor(at: top / chunk, step: -1)]
        var seen = Set<Int64>(), recent: [Int64] = [], spent: Int64 = 0, said = Date(); let began = Date()
        let mark = { (c: Int64) -> ClosedRange<Int64> in c * chunk...(c * chunk + chunk - 1) }
        while spent < budget, !cursors.isEmpty {
            for i in cursors.indices.reversed() {
                guard let c = cursors[i].next(skip: seen) else { cursors.remove(at: i); continue }
                seen.insert(c); recent.append(c); if recent.count > 6 { recent.removeFirst() }
                send(entered, ids: [mark(c)], wid: wid, pid: pid, at: CGPoint(x: -5, y: -5), screen: CGPoint(x: -5, y: -5))
                spent += chunk
                // 앱이 이벤트를 다 처리하기 전에 비트를 볼 수 있어서(실측 1~2묶음 늦음), 최근에 보낸 몇 묶음을 함께 남긴다
                if follows(wid) == true {
                    usleep(30_000)
                    book.apps[key(pid, born), default: []].append(c * chunk)
                    book.anchors.append([born, Double(c * chunk)])
                    // 창 밖에서 들어온 채로 두지 않는다. 그대로 두면 이어지는 호버의 이동을 페이지가 받지 못할 때가 있다(실측)
                    let found = recent.sorted().map(mark)
                    send(exited, ids: found, wid: wid, pid: pid, at: CGPoint(x: -5, y: -5), screen: CGPoint(x: -5, y: -5)); usleep(30_000)
                    return found
                }
                if Date().timeIntervalSince(said) > 5 { said = Date(); progress("finding the way to hover in \(app)… \(spent / 1000)k tried") }
            }
        }
        throw VMError("hover could not be set up in this window after \(Int(Date().timeIntervalSince(began))) seconds (its app has run for a long time). Nothing was done; use click instead, or read to see what is there")
    }

    private struct Cursor {
        var at: Int64; let step: Int64; var limit: Int = .max; var below: Int64 = .max
        mutating func next(skip: Set<Int64>) -> Int64? {
            while at >= 0, at < below, limit > 0 {
                let c = at; at += step; limit -= 1
                if !skip.contains(c) { return c }
            }
            return nil
        }
    }

    /// 창 서버가 지금 새로 내주는 번호. 이 프로세스는 오래전에 받은 묶음을 쓰고 있을 수 있어, 새로 띄운 vmouse 가 받은 번호로 잰다.
    private static func newest() throws -> Int64 {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: Bundle.main.executablePath ?? CommandLine.arguments[0]); p.arguments = ["region-top"]
        p.standardOutput = out; p.standardError = FileHandle.nullDevice
        try p.run()
        let end = Date().addingTimeInterval(5); while p.isRunning, Date() < end { usleep(10_000) }
        if p.isRunning { p.terminate() }
        guard let s = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8), let n = Int64(s.trimmingCharacters(in: .whitespacesAndNewlines)), n > 0 else {
            throw VMError("hover could not read the system's current window region number; nothing was done")
        }
        return n
    }

    /// region-top 명령: 화면 밖에 보이지 않는 창을 잠깐 띄워 그 창이 받은 번호를 찍는다. 새 프로세스라 창 서버가 새 묶음을 준다.
    static func printNewest() -> Never {
        _ = NSApplication.shared
        let w = NSWindow(contentRect: NSRect(x: -30000, y: -30000, width: 2, height: 2), styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false; w.alphaValue = 0
        w.orderFrontRegardless()
        let r = region(of: w); w.close()
        if let r { print(r); exit(0) }
        exit(1)
    }

    /// 우리 창의 영역 번호. AppKit 안쪽 객체에서 읽는다.
    static func region(of win: NSWindow) -> Int64? {
        guard let cls = NSClassFromString("_NSTrackingAreaAKManager") else { return nil }
        let sel = NSSelectorFromString("_structuralRegionID")
        var c: AnyClass? = object_getClass(win)
        while let cc = c {
            var n: UInt32 = 0
            if let list = class_copyIvarList(cc, &n) {
                defer { free(list) }
                for k in 0..<Int(n) where ivar_getTypeEncoding(list[k])?.pointee == 64 {
                    if let v = object_getIvar(win, list[k]) as AnyObject?, v.isKind(of: cls), v.responds(to: sel) {
                        return v.perform(sel).map { Int64(Int(bitPattern: $0.toOpaque())) }
                    }
                }
            }
            c = class_getSuperclass(cc)
        }
        return nil
    }

    private static func started(_ pid: pid_t) -> Double? {
        var info = proc_bsdinfo()
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else { return nil }
        return Double(info.pbi_start_tvsec) + Double(info.pbi_start_tvusec) / 1e6
    }
    static func booted() -> Double {
        var tv = timeval(), size = MemoryLayout<timeval>.size
        sysctlbyname("kern.boottime", &tv, &size, nil, 0)
        return Double(tv.tv_sec)
    }
    private static func key(_ pid: pid_t, _ born: Double) -> String { "\(pid)@\(Int(born))" }

    /// 찾은 번호를 적어 두는 곳. 번호는 다시 켜면 처음부터 매겨지므로 켠 시각이 다르면 버린다.
    struct Book: Codable {
        struct Found: Codable { let pid: pid_t; let ids: [ClosedRange<Int64>]; var sure: Bool? }
        var boot: Double = Hover.booted()
        var wins: [String: Found] = [:]
        var apps: [String: [Int64]] = [:]
        var anchors: [[Double]] = []   // [앱이 켜진 시각, 그 앱에서 찾은 번호]
        static var path: String { Turn.dir + "vmouse-hover.json" }
        static func load() -> Book {
            guard let d = FileManager.default.contents(atPath: path), let b = try? JSONDecoder().decode(Book.self, from: d), abs(b.boot - Hover.booted()) < 2 else { return Book() }
            return b
        }
        func save() {
            var b = self
            if b.wins.count > 300 { b.wins = [:] }
            if b.anchors.count > 200 { b.anchors.removeFirst(b.anchors.count - 200) }
            if let d = try? JSONEncoder().encode(b) { FileManager.default.createFile(atPath: Book.path, contents: d, attributes: [.posixPermissions: 0o600]) }
        }
        /// 앱이 켜진 시각으로 번호를 짐작한다. 켠 때(0)와 지금(top), 전에 찾은 앱들 사이를 선으로 잇는다.
        func estimate(_ born: Double, top: Int64) -> Int64 {
            let now = Date().timeIntervalSince1970
            let pts = ([[boot, 0], [now, Double(top)]] + anchors.filter { $0.count == 2 && $0[0] > boot && $0[0] < now && $0[1] < Double(top) }).sorted { $0[0] < $1[0] }
            guard let hi = pts.firstIndex(where: { $0[0] >= born }), hi > 0 else { return born <= boot ? 0 : top }
            let a = pts[hi - 1], b = pts[hi], f = b[0] > a[0] ? (born - a[0]) / (b[0] - a[0]) : 0
            return Int64(max(0, min(Double(top), a[1] + f * (b[1] - a[1]))))
        }
    }

    // MARK: 호버 걸기와 풀기

    private struct Held { let win: Win; let ids: [ClosedRange<Int64>]; let tap: CFMachPort?; let source: CFRunLoopSource?; let token: Int; let woke: Bool; var at = CGPoint.zero }   // 탭을 못 만들면 nil: 사용자 이동을 막지는 못해도 풀기는 한다
    private static var held: Held?
    private static var tokens = 0
    private static let lock = NSRecursiveLock()
    static let holdFor: Double = 30

    /// 창 안의 p 에 호버를 건다. 다른 창에 걸어 둔 호버는 먼저 푼다.
    @discardableResult static func start(_ m: VMouse, at p: CGPoint, progress: (String) -> Void = { _ in }) throws -> Bool {
        let w = m.win
        release()
        let (ids, sure) = try ids(for: w, progress: progress)
        // 사용자가 그 앱을 쓰고 있으면 키 창을 바꾸지 않는다. 사용자가 치는 글이 다른 창으로 갈 수 있다
        let woke = Sky.front()?.pid != w.pid
        // 탭을 먼저 건다. 활성을 알린 순간부터 사용자의 실제 이동이 그 앱으로 가고, 섞이면 페이지가 호버를 놓친다(실측)
        hold(w, ids, woke: woke)
        if woke {
            Sky.tell(window: w.id, active: true, pid: w.pid); usleep(20_000)
            if let psn = psn(w) { Sky.makeKey(psn: psn, window: w.id); usleep(80_000) }
        }
        send(entered, ids: ids, wid: w.id, pid: w.pid, at: p, screen: m.screen(p))
        usleep(30_000)
        let nudge = CGPoint(x: max(0, p.x - 3), y: max(0, p.y - 3))
        try m.move(nudge); usleep(40_000); try m.move(p)
        lock.withLock { if held?.win.id == w.id { held?.at = p } }
        return sure
    }

    /// 걸어 둔 호버를 푼다. unless 창에 걸린 것이면 그대로 둔다.
    static func release(unless keep: UInt32? = nil) {
        lock.lock()
        guard let h = held, h.win.id != keep else { lock.unlock(); return }
        held = nil
        lock.unlock()
        // 탭은 마지막에 뗀다. 먼저 떼면 사용자의 실제 이동이 섞여 페이지가 호버를 놓친다(실측)
        func paused(_ body: () -> Void) { guard let tap = h.tap else { return body() }; CGEvent.tapEnable(tap: tap, enable: false); body(); usleep(2_000); CGEvent.tapEnable(tap: tap, enable: true) }
        // 페이지는 앱이 활성일 때만 나감을 처리한다(WebFrame.cpp 의 isActive 검사). 그사이 비활성이 됐을 수 있어 잠깐 다시 활성을 알린다.
        // 창 밖으로 옮기는 이동은 쓰지 않는다. 웹 보기가 첫 응답자면 보기 밖 이동은 버린다(WebViewImpl.mm 의 mouseMoved)
        let wake = h.woke && Sky.front()?.pid != h.win.pid
        if wake { Sky.tell(window: h.win.id, active: true, pid: h.win.pid); usleep(20_000); if let psn = psn(h.win) { Sky.makeKey(psn: psn, window: h.win.id); usleep(60_000) } }
        let at = CGPoint(x: h.win.frame.minX + h.at.x, y: h.win.frame.minY + h.at.y)
        // 나감의 창 안 위치가 페이지에는 마우스 위치로 간다. 창 밖으로 준다. 화면 위치까지 밖이면 이벤트가 사라질 때가 있어 화면 위치는 창 안에 둔다(실측)
        paused { send(exited, ids: h.ids, wid: h.win.id, pid: h.win.pid, at: CGPoint(x: -5, y: -5), screen: at) }
        // 페이지는 따로 도는 프로세스라 늦게 받는다. 그 전에 비활성이 되면 나감을 버린다.
        // 다른 창에 가려진 페이지는 화면을 그리지 않아 이동의 답을 미루고, 그동안 온 이벤트는 쌓인다(WebPage.cpp 의 shouldDeferDidReceiveEvent).
        // 그런 페이지에서는 나감이 늦게 처리되어 호버 모양이 남을 수 있지만, 가려져 있어 보이지 않고 다음 클릭이나 활성 변화 때 풀린다
        usleep(150_000)
        // 활성이라고 믿는 앱은 사용자의 실제 마우스 이동까지 받는다(실측). 우리가 깨운 앱이면 바로 비활성을 알린다
        if wake { Sky.tell(window: h.win.id, active: false); usleep(20_000) }
        if let tap = h.tap, let source = h.source {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            CFMachPortInvalidate(tap)
        }
    }

    static var holding: UInt32? { lock.withLock { held?.win.id } }

    /// 우리 이벤트는 탭을 거치면 다른 창으로 간다(실측). 보내는 동안만 탭을 끈다.
    static func quiet(_ pid: pid_t, _ body: () -> Void) {
        lock.lock(); defer { lock.unlock() }
        guard let tap = held?.tap, held?.win.pid == pid else { body(); return }
        CGEvent.tapEnable(tap: tap, enable: false)
        body(); usleep(2_000)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private static func hold(_ w: Win, _ ids: [ClosedRange<Int64>], woke: Bool) {
        let mask: CGEventMask = (1 << CGEventType.mouseMoved.rawValue) | (1 << UInt64(entered)) | (1 << UInt64(exited))
        let tap = CGEvent.tapCreateForPid(pid: w.pid, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, e, _ in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { Hover.wake(); return Unmanaged.passUnretained(e) }
            // 사용자가 그 앱으로 옮겨 가면 호버를 놓아준다
            if let h = Hover.holdingPid, Sky.front()?.pid == h { DispatchQueue.global().async { Hover.release() }; return Unmanaged.passUnretained(e) }
            return nil
        }, userInfo: nil)
        let source = tap.flatMap { CFMachPortCreateRunLoopSource(nil, $0, 0) }
        lock.lock()
        tokens += 1; let token = tokens
        held = Held(win: w, ids: ids, tap: tap, source: source, token: token, woke: woke)
        if let tap, let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes); CGEvent.tapEnable(tap: tap, enable: true) }
        lock.unlock()
        DispatchQueue.global().asyncAfter(deadline: .now() + holdFor) { if lock.withLock({ held?.token == token }) { release() } }
    }
    private static var holdingPid: pid_t? { lock.withLock { held?.win.pid } }
    private static func wake() { lock.withLock { if let tap = held?.tap { CGEvent.tapEnable(tap: tap, enable: true) } } }

    private static func psn(_ w: Win) -> [UInt8]? {
        guard let mainConn = Sky.mainConn, let winOwner = Sky.winOwner, let connPSN = Sky.connPSN else { return nil }
        var conn: UInt32 = 0; var p = [UInt8](repeating: 0, count: 8)
        guard winOwner(mainConn(), w.id, &conn) == 0, connPSN(conn, &p) == 0 else { return nil }
        return p
    }

    /// 범위의 번호마다 들어옴이나 나감을 보낸다. 틀린 번호는 앱이 버린다.
    private static func send(_ type: UInt32, ids: [ClosedRange<Int64>], wid: UInt32, pid: pid_t, at p: CGPoint, screen: CGPoint) {
        guard let setInt = Sky.setInt, let setLoc = Sky.setLoc, let post = Sky.postToPid,
              let e = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: screen, mouseButton: .left),
              let t = CGEventType(rawValue: type) else { return }
        e.type = t
        setInt(e, 60, 1); setInt(e, 40, Int64(pid)); for f: UInt32 in [51, 91, 92] { setInt(e, f, Int64(wid)) }
        setLoc(e, p)
        quiet(pid) { for r in ids { for id in r { setInt(e, 61, id); post(pid, e) } } }
    }

}
