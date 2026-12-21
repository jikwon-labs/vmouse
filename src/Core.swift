// 가상 마우스 핵심부. 시스템 공용 커서(HID 입력 줄기)를 거치지 않고 창 하나에만 마우스 이벤트를 보낸다.
// 이벤트 구성은 공개 구현 trycua/cua(MIT)의 cua-driver 를 참고했다.
import Cocoa
import ApplicationServices

/// ko 는 명령줄에서 사람에게 보일 글. 없으면 AI 에게 주는 영어 글을 그대로 보인다.
struct VMError: Error, CustomStringConvertible { let description: String; let ko: String; init(_ s: String, ko: String? = nil) { description = s; self.ko = ko ?? s } }

let debug = ProcessInfo.processInfo.environment["VMOUSE_DEBUG"] != nil

enum Sky {
    static let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    static func sym<T>(_ name: String, _ type: T.Type) -> T? {
        guard let p = dlsym(handle, name) else { return nil }
        return unsafeBitCast(p, to: type)
    }
    typealias PostToPid = @convention(c) (pid_t, CGEvent) -> Void
    typealias SetInt = @convention(c) (CGEvent, UInt32, Int64) -> Void
    typealias SetLoc = @convention(c) (CGEvent, CGPoint) -> Void
    typealias PostRecord = @convention(c) (UnsafeRawPointer, UnsafePointer<UInt8>) -> Int32
    typealias MainConn = @convention(c) () -> UInt32
    typealias WinOwner = @convention(c) (UInt32, UInt32, UnsafeMutablePointer<UInt32>) -> Int32
    typealias ConnPSN = @convention(c) (UInt32, UnsafeMutableRawPointer) -> Int32
    static let postToPid = sym("SLEventPostToPid", PostToPid.self)
    static let setInt = sym("SLEventSetIntegerValueField", SetInt.self)
    static let setLoc = sym("CGEventSetWindowLocation", SetLoc.self)
    static let postRecord = sym("SLPSPostEventRecordTo", PostRecord.self)
    static let mainConn = sym("SLSMainConnectionID", MainConn.self)
    static let winOwner = sym("SLSGetWindowOwner", WinOwner.self)
    static let connPSN = sym("SLSGetConnectionPSN", ConnPSN.self)
    typealias FrontPSN = @convention(c) (UnsafeMutableRawPointer) -> Int32
    typealias SetFront = @convention(c) (UnsafeRawPointer, UInt32, UInt32) -> Int32
    typealias PSNPid = @convention(c) (UnsafeRawPointer, UnsafeMutablePointer<pid_t>) -> Int32
    static let frontPSN = sym("_SLPSGetFrontProcess", FrontPSN.self)
    static let setFront = sym("SLPSSetFrontProcessWithOptions", SetFront.self) ?? sym("_SLPSSetFrontProcessWithOptions", SetFront.self)
    static let psnPid: PSNPid? = dlsym(dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY), "GetProcessPID").map { unsafeBitCast($0, to: PSNPid.self) }
    static func front() -> (psn: [UInt8], pid: pid_t)? {
        guard let frontPSN, let psnPid else { return nil }
        var psn = [UInt8](repeating: 0, count: 8), pid: pid_t = 0
        return frontPSN(&psn) == 0 && psnPid(psn, &pid) == 0 ? (psn, pid) : nil
    }
    typealias KeyHolder = @convention(c) (UnsafeMutableRawPointer, UnsafeMutableRawPointer) -> Int32
    typealias StealKey = @convention(c) (UInt32, UInt32, UnsafeMutablePointer<UInt32>) -> Int32
    typealias ReleaseKey = @convention(c) (UInt32) -> Int32
    private static let keyHolder = sym("SLPSGetKeyFocusProcess", KeyHolder.self), stealKey = sym("SLPSStealKeyFocusReturningID", StealKey.self), releaseKey = sym("SLPSReleaseKeyFocusWithID", ReleaseKey.self)
    static let seesKeys = keyHolder != nil && stealKey != nil && releaseKey != nil && mainConn != nil
    /// 맨 앞 앱이 아니면서 키보드를 쥐고 있는 앱. 뒤에 있는 앱이 맥의 메뉴를 펼치면 맨 앞 앱은 그대로인데 글자만 그 메뉴로 들어간다.
    static func keyThief() -> pid_t? {
        guard let keyHolder, let psnPid else { return nil }
        var psn = [UInt8](repeating: 0, count: 64), own = psn, pid: pid_t = 0
        return keyHolder(&psn, &own) == 0 && own[0] == 0 && psnPid(psn, &pid) == 0 ? pid : nil
    }
    /// pid 가 쥔 키보드를 사용자가 쓰던 앱에 돌려준다. 잠깐 가져왔다가 놓으면 그 메뉴가 곧바로 닫힌다(실측 10ms 안). esc 를 보내 닫으면 그사이 친 글자를 잃는다.
    static func returnKeys(from pid: pid_t) {
        guard let stealKey, let releaseKey, let mainConn, keyThief() == pid else { return }
        var id: UInt32 = 0; returned = Date(); if stealKey(mainConn(), 0, &id) == 0 { _ = releaseKey(id) }
    }
    /// 방금 돌려줬으면 사용자의 앱이 아직 글자를 받을 준비가 안 됐을 수 있다.
    private static var returned = Date.distantPast
    static var handingBack: Bool { Date().timeIntervalSince(returned) < 0.06 }
    /// 창 하나를 그 앱 안에서 키 창으로 만드는 기록 쌍.
    static func makeKey(psn: [UInt8], window: UInt32) {
        guard let postRecord else { return }
        for kind in [1, 2] as [UInt8] {
            var rec = [UInt8](repeating: 0, count: 0xF8)
            rec[0x04] = 0xF8; rec[0x08] = kind; rec[0x3A] = 0x10
            for i in 0x20..<0x30 { rec[i] = 0xFF }
            withUnsafeBytes(of: window.littleEndian) { for i in 0..<4 { rec[0x3C + i] = $0[i] } }
            _ = postRecord(psn, rec)
        }
    }
    /// 지금 보고 있는 데스크탑(Space)의 번호.
    static func space() -> UInt64 { guard let mainConn, let activeSpace else { return 0 }; return activeSpace(mainConn()) }
    private static let activeSpace = sym("SLSGetActiveSpace", (@convention(c) (UInt32) -> UInt64).self)
    static var ready: Bool { postToPid != nil && setInt != nil && setLoc != nil && postRecord != nil && setFront != nil && front() != nil }

    // primer 를 받아 깨어 있는 창. 앱이 앞으로 나오거나 뒤로 가면 처음부터 다시 한다
    private static var live: [UInt32: pid_t] = [:], lock = NSLock()
    static func awake(_ id: UInt32) -> Bool { lock.withLock { live[id] != nil } }
    static func woke(_ id: UInt32, _ pid: pid_t) { lock.withLock { live = live.filter { $0.value != pid }; live[id] = pid } }
    static func watch() {
        for n in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didDeactivateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: n, object: nil, queue: nil) { e in
                guard let pid = (e.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier else { return }
                lock.withLock { live = live.filter { $0.value != pid } }
            }
        }
    }

    private static var used: [UInt32: (pid: pid_t, at: Date)] = [:]
    /// 한동안 쓰지 않은 앱에는 "비활성" 을 알린다. 사용자가 지금 쓰고 있는 앱은 건드리지 않는다.
    static func rest(after s: Double) {
        for (id, u) in used where Date().timeIntervalSince(u.at) >= s { if front()?.pid == u.pid { used[id] = nil } else { tell(window: id, active: false) } }
    }
    /// 창을 앞으로 올리지 않고 대상 앱에게만 "활성/비활성" 을 알린다. 사용자의 앞 창에는 아무것도 보내지 않는다.
    @discardableResult static func tell(window: UInt32, active: Bool, pid: pid_t = 0) -> Bool {
        used[window] = active ? (pid, Date()) : nil
        if !active { lock.withLock { live[window] = nil } }
        guard let postRecord, let mainConn, let winOwner, let connPSN else { return false }
        var conn: UInt32 = 0
        guard winOwner(mainConn(), window, &conn) == 0 else { return false }
        var psn = [UInt8](repeating: 0, count: 8)
        guard connPSN(conn, &psn) == 0 else { return false }
        var rec = [UInt8](repeating: 0, count: 0xF8)
        rec[0x04] = 0xF8; rec[0x08] = 0x0D
        withUnsafeBytes(of: window.littleEndian) { for i in 0..<4 { rec[0x3C + i] = $0[i] } }
        rec[0x8A] = active ? 1 : 2
        return postRecord(psn, rec) == 0
    }
}

struct Win { let id: UInt32, pid: pid_t, app: String, title: String, frame: CGRect, layer: Int, onScreen: Bool; var alpha = 1.0   // 메뉴는 닫힐 때 0.25초쯤 흐려지며 남아 있다
    var json: [String: Any] { ["window_id": id, "pid": pid, "app": app, "title": title, "layer": layer, "on_screen": onScreen,
        "x": frame.minX, "y": frame.minY, "width": frame.width, "height": frame.height] } }

func listWindows(all: Bool = false, only: UInt32? = nil) -> [Win] {
    let opt: CGWindowListOption = only != nil ? [.optionIncludingWindow] : all ? [.optionAll] : [.optionOnScreenOnly]
    let raw = CGWindowListCopyWindowInfo(opt, only ?? kCGNullWindowID) as? [[String: Any]] ?? []
    return raw.compactMap { d in
        guard let id = d[kCGWindowNumber as String] as? UInt32, let pid = d[kCGWindowOwnerPID as String] as? pid_t,
              let b = d[kCGWindowBounds as String] as? NSDictionary, let f = CGRect(dictionaryRepresentation: b) else { return nil }
        return Win(id: id, pid: pid, app: d[kCGWindowOwnerName as String] as? String ?? "", title: d[kCGWindowName as String] as? String ?? "",
                   frame: f, layer: d[kCGWindowLayer as String] as? Int ?? 0, onScreen: d[kCGWindowIsOnscreen as String] as? Bool ?? false, alpha: d[kCGWindowAlpha as String] as? Double ?? 1)
    }
}
func window(_ id: UInt32) throws -> Win {
    guard let w = listWindows(only: id).first(where: { $0.id == id }) else {
        if listWindows(all: true).contains(where: { $0.id == id }) { throw VMError("window \(id) is minimized, hidden or on another desktop, so nothing was done. Give app instead of window_id to bring a minimized or hidden window back without taking the user's focus", ko: "창 \(id) 은 최소화했거나 숨겼거나 다른 데스크탑에 있습니다") }
        throw VMError("there is no window \(id); it may have been closed. Give app, or call windows", ko: "창 \(id) 이 없습니다. vmouse windows 로 번호를 확인하세요")
    }
    return w
}

enum Button: String { case left, right, middle
    var cg: CGMouseButton { self == .left ? .left : self == .right ? .right : .center }
    var down: CGEventType { self == .left ? .leftMouseDown : self == .right ? .rightMouseDown : .otherMouseDown }
    var up: CGEventType { self == .left ? .leftMouseUp : self == .right ? .rightMouseUp : .otherMouseUp }
    var drag: CGEventType { self == .left ? .leftMouseDragged : self == .right ? .rightMouseDragged : .otherMouseDragged }
}
func flags(_ mods: [String]) throws -> CGEventFlags {
    var f: CGEventFlags = []
    for m in mods { switch m.lowercased() {
        case "cmd", "command": f.insert(.maskCommand); case "shift": f.insert(.maskShift)
        case "alt", "option": f.insert(.maskAlternate); case "ctrl", "control": f.insert(.maskControl)
        default: throw VMError("unknown modifier \"\(m)\"; use cmd, shift, alt or ctrl") } }
    return f
}

/// 다른 AI 가 띄운 vmouse 와 같은 앱을 동시에 조작하지 않게 한다. 앱마다 잠금 파일 하나를 쓰고, 끝날 때 누가 언제 썼는지 적어 둔다.
final class Turn {
    private let fd: Int32; private(set) var shared = false   // 바로 전에 다른 vmouse 가 이 앱을 썼는지
    static let dir: String = {
        var b = [CChar](repeating: 0, count: 1024); let n = confstr(_CS_DARWIN_USER_TEMP_DIR, &b, b.count)
        return n > 0 ? String(cString: b) : NSTemporaryDirectory()
    }()
    init(pid: pid_t, app: String, stop: () -> Bool) throws {
        fd = open(Self.dir + "vmouse-\(pid).lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600); guard fd >= 0 else { return }
        let end = Date().addingTimeInterval(30)
        while flock(fd, LOCK_EX | LOCK_NB) != 0 {
            if stop() { close(fd); throw VMError("cancelled") }
            guard errno == EWOULDBLOCK || errno == EINTR, Date() < end else { close(fd); throw VMError("another AI is using \(app) through vmouse right now, so nothing was done. Try again later or tell the user") }
            usleep(30_000)
        }
        var b = [UInt8](repeating: 0, count: 64); let n = pread(fd, &b, 64, 0), p = n > 0 ? String(decoding: b.prefix(n), as: UTF8.self).split(separator: " ") : []
        if p.count >= 2, let who = Int32(p[0]), let at = Double(p[1]) { shared = who != getpid() && Date().timeIntervalSince1970 - at < 15 }
    }
    /// 끝난 앱의 잠금 파일을 지운다. 앱을 켤 때마다 번호가 새로 매겨져 그대로 두면 계속 쌓인다.
    static func sweep() {
        for n in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where n.hasPrefix("vmouse-") && n.hasSuffix(".lock") {
            guard let pid = pid_t(n.dropFirst(7).dropLast(5)), kill(pid, 0) != 0, errno == ESRCH else { continue }
            let f = open(dir + n, O_RDWR | O_CLOEXEC); guard f >= 0 else { continue }
            if flock(f, LOCK_EX | LOCK_NB) == 0 { unlink(dir + n) }; close(f)
        }
    }
    func done() {
        guard fd >= 0 else { return }
        let s = "\(getpid()) \(Date().timeIntervalSince1970) "; ftruncate(fd, 0); _ = s.withCString { pwrite(fd, $0, strlen($0), 0) }
        flock(fd, LOCK_UN); close(fd)
    }
}

/// 사용자가 쓰던 자리를 지킨다. 동작하는 동안과 그 뒤 몇 초 동안, 사용자가 옮기지 않았는데 맨 앞 앱이나 키보드가 바뀌면 곧바로 되돌린다.
/// 대상 앱만이 아니라 그 동작으로 튀어나온 다른 앱도 되돌린다. 그사이 친 글자는 KeyShield 가 쥐고 있다가 돌려준다.
final class FrontGuard {
    typealias App = (psn: [UInt8], pid: pid_t)
    private var before: App?; private let target: pid_t, mine: UInt32?
    private var running = true; private(set) var restored = 0
    private var alive = false   // 감시가 돌고 있는지. 끝난 감시의 자리를 이어받으면 그사이 옮겨 간 사용자를 엉뚱한 곳으로 되돌린다
    private static var last: FrontGuard?, acted = Date.distantPast
    static var calm = 0.0   // 방금 한 동작이 멎는 데 더 걸리면 그 시간. 브라우저는 스크롤을 미끄러지듯 옮긴다
    private let done = DispatchSemaphore(value: 0), bell = DispatchSemaphore(value: 0)
    private var space = Sky.space(), soon = Date.distantPast, until = Date.distantPast
    /// 사용자와 같은 앱의 다른 창에서 일할 때, 사용자가 쓰던 창. 있으면 지금 그 앱의 키보드가 AI 의 창에 가 있다는 뜻이다.
    private var home: UInt32?, since = Date()
    private var returning = false, seen = Date.distantPast   // 요청은 끝났는데 앱이 느려 아직 창이 바뀌지 않았다. 바뀌면 그때 돌려준다
    /// 사용자의 창을 위로 올리면서 그 아래로 내려간 AI 의 창.
    private static var lowered: (pid: pid_t, mine: UInt32, home: UInt32, at: Date)?
    /// 앱 이름만으로 맨 위 창을 고를 때 쓴다. 사용자의 창을 우리가 올려 둔 것이면, AI 가 일하던 창으로 이어 간다.
    static func working(_ top: Win) -> Win {
        guard let l = lowered, l.pid == top.pid, l.home == top.id, Date().timeIntervalSince(l.at) < 60, let w = listWindows(only: l.mine).first(where: { $0.id == l.mine && $0.onScreen }) else { return top }
        return w
    }
    /// 지금 켜지는 중인 앱. 다 켜진 뒤에야 앞으로 나오는 앱도 있어, 켜진 뒤 12초가 지날 때까지 감시를 끝내지 않는다. 아무리 늦어도 90초까지만 본다.
    private static var opening: (id: String, from: Date, ready: Date?)?, openLock = NSLock()
    static func opens(_ path: String) { let id = Bundle(path: path)?.bundleIdentifier ?? path; openLock.withLock { opening = (id, Date(), nil) } }
    private static func stillOpening() -> Bool {
        openLock.withLock {
            guard var o = opening else { return false }
            if o.ready == nil, NSWorkspace.shared.runningApplications.contains(where: { ($0.bundleIdentifier == o.id || $0.bundleURL?.path == o.id) && $0.isFinishedLaunching }) { o.ready = Date() }
            let on = Date().timeIntervalSince(o.from) < 90 && (o.ready.map { Date().timeIntervalSince($0) < 12 } ?? true); opening = on ? o : nil; return on
        }
    }
    /// 동작을 마친 뒤 지켜보는 시간. 새 창이나 다른 앱은 몇 초 뒤에 튀어나오기도 한다.
    static let tail = 5.0

    /// window 는 AI 가 만질 창.
    init(target: pid_t, window: UInt32? = nil) {
        self.target = target; mine = window
        // 앞 동작의 감시가 아직 남아 있으면 이어받는다. 그사이 대상 앱이 앞으로 나왔어도 되돌릴 자리를 잃지 않는다
        let prev = Self.last, old = prev?.alive == true ? prev : nil; Self.last = nil; until = old?.until ?? until
        if let old = prev { old.running = false; old.bell.signal(); old.done.wait(); if old.restored > 0 { VMouse.cool() } }
        Self.lookHands(first: old == nil); let now = Sky.front()
        if let old, let b = old.before, let now, now.pid != b.pid, !old.moved(to: now.pid) { before = b } else { before = now }
        if debug { print("guard before=\(before?.pid ?? -1) target=\(target) t=\(Date().timeIntervalSince1970)") }
        guard let before else { done.signal(); return }
        if before.pid == target {   // 사용자가 이 앱을 쓰는 중이다. 다른 창이면 일을 마치고 그 창으로 돌려준다
            if let h = old?.home { home = h; since = old!.since } else if let window, let h = Access.focusedWindow(target) ?? Access.focusedWindow(target), h != window { home = h }
            if home == window { home = nil }
            // 사용자와 같은 창이면 이 동작은 지킬 것이 없다. 다만 앞서 연 앱이 아직 켜지는 중이면 그 감시는 이어 간다
            guard home != nil || (old != nil && Self.stillOpening()) else { done.signal(); return }
        }
        alive = true
        // 감시가 끝난 뒤에는 쥐지 않는다. 끝난 감시는 사용자가 다른 앱을 누른 것을 모르니 모든 글자를 엉뚱한 곳으로 가는 것으로 잘못 보고, 쥔 글자를 풀어 줄 쪽도 없다
        KeyShield.shared.up(self, { [weak self] in guard let self, self.alive else { return false }; return self.astray() }, { [bell] in bell.signal() }, { [weak self] in
            // 되돌리기가 늦으면 엉뚱한 앱에 넣느니 사용자가 쓰던 앱에 바로 보낸다. 그 사이 사용자가 옮겨 갔으면 지금 키보드가 있는 곳으로 보낸다
            if let self, self.alive, self.astray(), let b = self.before { KeyShield.shared.hand(to: b.pid) } else { KeyShield.shared.release() }
        })
        Thread.detachNewThread { [self] in
            while running {
                _ = bell.wait(timeout: .now() + .milliseconds(4)); Self.lookHands(); if !look() { alive = false; break }
            }
            settleKeys(); done.signal()
        }
    }
    /// 지금 글자를 치면 사용자의 자리가 아닌 곳으로 가는지. 키를 칠 때마다 부른다.
    private func astray() -> Bool {
        guard let b = before, let now = Sky.front() else { return false }
        if now.pid != b.pid { return !moved(to: now.pid) }
        return Sky.keyThief().map { $0 == target && $0 != b.pid } ?? false || (Sky.handingBack && target != b.pid) || home != nil
    }
    /// 한 번 살핀다. 더 지킬 것이 없으면 false.
    private func look() -> Bool {
        guard let b = before, let now = Sky.front() else { return true }
        if now.pid != b.pid {
            if NSRunningApplication(processIdentifier: b.pid)?.isTerminated ?? true { KeyShield.shared.release(); return false }   // 쓰던 앱이 꺼졌다. 지킬 자리가 없다
            if moved(to: now.pid) {   // 사용자가 직접 옮겨 갔다. 이제 그 자리를 지킨다
                KeyShield.shared.release(); before = now; space = Sky.space(); home = nil; return now.pid != target
            }
            if debug { print("guard hit t=\(Date().timeIntervalSince1970) by=\(now.pid)") }
            giveFront(b); restored += 1; return true
        }
        if returning, Date().timeIntervalSince(seen) > 0.05 { seen = Date(); goHome(); if home == nil { returning = false } }
        guard KeyShield.shared.holding else { return true }
        if let t = Sky.keyThief(), t == target, t != b.pid { Sky.returnKeys(from: t); for _ in 0..<40 where Sky.keyThief() == t { usleep(1_000) } }
        if Sky.handingBack || KeyShield.shared.bracing { return true }
        goHome(); KeyShield.shared.release(); return true
    }
    /// 사용자가 쓰던 앱을 앞으로 돌려놓고, 정말 돌아올 때까지 기다린다.
    private func giveFront(_ b: App) {
        let w = listWindows().first { $0.pid == b.pid && $0.layer == 0 }?.id
        for _ in 0..<5 {
            _ = Sky.setFront?(b.psn, w ?? 0, 0x200); if let w { Sky.makeKey(psn: b.psn, window: w) }
            for _ in 0..<30 { if Sky.front()?.pid == b.pid { return }; usleep(1_000) }
        }
    }
    /// 같은 앱 안에서 사용자가 쓰던 창으로 키보드를 돌려놓는다.
    private func goHome() {
        guard let h = home else { return }
        if Access.focusedWindow(target) == h { return }; home = nil   // AI 가 아직 손대기 전이면 계속 지킨다
        for _ in 0..<60 where Date().timeIntervalSince(Keys.sent) < 0.04 { usleep(5_000) }   // 보낸 글자를 앱이 다 받기 전에 바꾸면 사용자의 창에 섞인다
        guard Self.pressed < since, listWindows(only: h).first?.onScreen == true else { return }   // 사용자가 그사이 직접 누른 창이 있으면 그대로 둔다
        for _ in 0..<3 {
            Access.raise(h, of: target)   // 이미 맨 앞인 앱 안에서는 setFront 와 makeKey 로 창이 바뀌지 않는다(실측)
            for _ in 0..<20 { if Access.focusedWindow(target) == h { restored += 1; if let mine { Self.lowered = (target, mine, h, Date()) }; return }; usleep(5_000) }
        }
    }
    /// 감시를 끝내기 전에 쥔 글자를 남기지 않는다.
    private func settleKeys() {
        for _ in 0..<60 where KeyShield.shared.holding { if !look() { break }; usleep(5_000) }
        if let b = before { KeyShield.shared.hand(to: b.pid) }
    }
    /// 요청 하나를 마쳤거나 허락을 물을 때 부른다.
    static func giveBack() {
        guard let g = last, g.home != nil else { return }
        // 누른 것을 앱이 처리해야 창이 바뀐다. 바뀌기 전에 보면 제자리로 잘못 안다
        for _ in 0..<40 where g.home != nil && Access.focusedWindow(g.target) == g.home { usleep(5_000) }   // 대개 여기서 끝난다
        VMouse.cool(); g.returning = true; g.bell.signal()
        DispatchQueue.global().asyncAfter(deadline: .now() + 3) { guard g.running, last === g else { return }; g.home = nil; g.end() }
    }

    // MARK: 사용자가 옮긴 것인지
    /// 글자를 치고 있다는 것만으로는 아니라고 본다. 치는 도중에 뺏기는 것이야말로 되돌려야 한다.
    /// 쓰던 앱이 아닌 곳을 눌렀거나, 앱을 바꾸는 단축키를 쳤거나, 데스크탑을 옮겼거나, 쓰던 앱이 사라졌을 때만 사용자의 전환이다.
    private func moved(to now: pid_t) -> Bool {
        func ago(_ d: Date) -> Double { Date().timeIntervalSince(d) }
        guard let b = before else { return true }
        if ago(max(Self.tabbed, KeyShield.shared.hotkey)) < 1 || ago(Self.elsewhere) < 1 || ago(Self.launcher) < 8 { return true }
        // 쓰던 앱에서 링크를 누르거나 Enter 를 쳐서 다른 앱을 연 것일 수 있다. AI 가 막 동작한 직후의 것만 AI 때문으로 본다
        if soon != .distantPast, ago(Self.acted) > 0.4, ago(max(Self.pressed, KeyShield.shared.enter)) < 1.5 { return true }
        guard let mine = NSRunningApplication(processIdentifier: b.pid), !mine.isTerminated, !mine.isHidden else { return true }
        if space != 0, Sky.space() != space { return true }   // 앱이 먼저 나오면 데스크탑은 그 뒤에 바뀐다. 이미 바뀌어 있으면 사용자가 넘긴 것이다
        // 암호나 허락을 묻는 맥의 창은 사용자가 답해야 한다
        return ["com.apple.loginwindow", "com.apple.SecurityAgent", "com.apple.UserNotificationCenter", "com.apple.coreservices.uiagent", "com.apple.LocalAuthentication.UIAgent", "com.apple.ScreenSaver.Engine", "com.apple.accessibility.universalAccessAuthWarn"]
            .contains(NSRunningApplication(processIdentifier: now)?.bundleIdentifier ?? "")
    }
    /// tabbed 는 ⌘Tab, pressed 는 마우스를 누른 때, elsewhere 는 그중 쓰던 앱이 아닌 곳, launcher 는 앱을 여는 곳(독, 알림, 실행기)을 쓴 때.
    private static var tabbed = Date.distantPast, pressed = Date.distantPast, elsewhere = Date.distantPast, launcher = Date.distantPast, wasDown = false, hands = NSLock()
    /// 마지막으로 누른 시각은 최대 0.5초 늦게 바뀌므로(실측), 지금 눌려 있는지를 보고 직접 적는다. ⌘Tab 은 손을 뗄 때 앱이 바뀌므로 누르는 동안 계속 적는다.
    private static func lookHands(first: Bool = false) {
        hands.withLock {
            let down = CGEventSource.buttonState(.hidSystemState, button: .left)
            if (down && !wasDown) || (first && CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .leftMouseDown) < 0.5) { pressed = Date(); place() }
            wasDown = down
            if let t = Sky.keyThief(), CGEventSource.keyState(.hidSystemState, key: 36) || CGEventSource.keyState(.hidSystemState, key: 76), launchers.contains(NSRunningApplication(processIdentifier: t)?.bundleIdentifier ?? "") { launcher = Date() }
            guard CGEventSource.flagsState(.hidSystemState).contains(.maskCommand) else { return }
            if CGEventSource.keyState(.hidSystemState, key: 48) || Date().timeIntervalSince(tabbed) < 0.1 { tabbed = Date() }
        }
    }
    private static let launchers: Set = ["com.apple.Spotlight", "com.raycast.macos", "com.runningwithcrayons.Alfred", "com.apple.dock", "com.apple.notificationcenterui", "com.apple.controlcenter", "com.apple.systemuiserver", "com.apple.WindowManager"]
    /// 누른 자리가 누구의 것인지 누른 순간에 본다. 나중에 보면 튀어나온 앱이 그 자리를 덮고 있을 수 있다.
    private static func place() {
        guard let p = CGEvent(source: nil)?.location else { return }
        var e: AXUIElement?, pid: pid_t = 0; let all = AXUIElementCreateSystemWide(); AXUIElementSetMessagingTimeout(all, 0.2)
        if AXUIElementCopyElementAtPosition(all, Float(p.x), Float(p.y), &e) == .success, let e { AXUIElementGetPid(e, &pid) }
        if pid == 0 || pid == getpid() { pid = listWindows().first { $0.layer == 0 && $0.frame.contains(p) }?.pid ?? 0 }
        let top = NSScreen.screens.first?.frame.height ?? 0, edge = !NSScreen.screens.contains { $0.visibleFrame.contains(CGPoint(x: p.x, y: top - p.y)) }
        if launchers.contains(NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "") { launcher = Date() } else if edge || pid != Sky.front()?.pid { elsewhere = Date() }
    }

    /// 뒤에서 연 앱이 스스로 앞으로 나오면(크롬은 켜질 때 몇 초씩 앞에 머문다) 사용자가 쓰던 자리로 되돌린다.
    static func hold(_ pid: pid_t, seconds: Double) { let g = FrontGuard(target: pid); g.finishLater(after: 150, watch: seconds) }
    /// 답을 먼저 돌려주고 감시만 더 한다. ms 는 프로그램이 끝날 때 기다려야 하는 최소 시간이다.
    func finishLater(after ms: Double, watch: Double = FrontGuard.tail) {
        Self.last = self; Self.acted = Date(); soon = Date().addingTimeInterval(ms / 1000); until = max(until, Date().addingTimeInterval(max(watch, ms / 1000))); let me = self
        func later(_ s: Double) { DispatchQueue.global().asyncAfter(deadline: .now() + s) { guard me.running, Self.last === me else { return }; if Self.stillOpening() { later(1) } else { me.end() } } }
        later(until.timeIntervalSinceNow)
    }
    private func end() { guard home == nil else { return }; running = false; alive = false; bell.signal(); done.wait(); done.signal(); KeyShield.shared.down(self) }
    /// 방금 한 동작이 화면에 나타날 시간을 준다. 읽기와 캡처 앞에서 부른다.
    static func settle(_ d: Double = 0.15) { let s = max(d, calm), left = s - Date().timeIntervalSince(acted); if left > 0, left <= s { usleep(useconds_t(left * 1_000_000)) }; calm = 0 }
    static func drain() { giveBack(); guard let g = last else { return }; for _ in 0..<40 where g.returning && g.home != nil { usleep(5_000) }; usleep(useconds_t(max(0, g.soon.timeIntervalSinceNow) * 1_000_000)); g.running = false; g.bell.signal(); g.done.wait(); last = nil; KeyShield.shared.down(g) }
    func finish(after ms: Double) { usleep(useconds_t(ms * 1000)); running = false; bell.signal(); done.wait(); goHome(); KeyShield.shared.down(self); if debug { print("guard end front=\(Sky.front()?.pid ?? -1) t=\(Date().timeIntervalSince1970)") } }
}

/// 창 하나를 겨냥하는 마우스. 좌표는 모두 창 왼쪽 위 기준 포인트(shot 이미지의 픽셀과 1:1).
final class VMouse {
    let win: Win
    private let src = CGEventSource(stateID: .privateState)
    private var group = Int64(DispatchTime.now().uptimeNanoseconds & 0x3fffffff)
    var onMark: ((Mark) -> Void)?   // AI 커서 표시용(화면 좌표)
    func screen(_ p: CGPoint) -> CGPoint { CGPoint(x: win.frame.minX + p.x, y: win.frame.minY + p.y) }

    init(_ id: UInt32) throws {
        guard Sky.ready else { throw VMError("vmouse cannot work on this macOS version: system functions it needs are missing. Tell the user to run vmouse doctor or look for an update", ko: "이 macOS 에서 필요한 시스템 함수를 찾지 못했습니다") }
        guard CGPreflightPostEventAccess() else {
            // 맥의 권한 창을 띄우고 목록에 이름을 올린다. 켜는 것은 사용자가 한다
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
            throw VMError("vmouse has no Accessibility permission. Tell the user to turn on vmouse, or the app that runs it, in System Settings > Privacy & Security > Accessibility (Device Control and Data Access on some macOS versions), then try again", ko: "손쉬운 사용 권한이 필요합니다. 시스템 설정 > 개인정보 보호 및 보안에서 vmouse 나 vmouse 를 실행한 앱을 켜세요")
        }
        win = try window(id)
        Hover.release(unless: id)   // 다른 창에서 일하면 걸어 둔 호버를 푼다
        guard win.pid != getpid(), win.app != "vmouse" else { throw VMError("this is vmouse's own window; only the user can press its buttons", ko: "vmouse 자신의 창(허락 버튼)은 누를 수 없습니다") }
    }
    private func sleep(_ ms: Double) { usleep(useconds_t(ms * 1000)) }
    func check(_ p: CGPoint) throws {
        guard p.x >= 0, p.y >= 0, p.x < win.frame.width, p.y < win.frame.height else {
            throw VMError("the point \(Int(max(-99_999, min(99_999, p.x)))),\(Int(max(-99_999, min(99_999, p.y)))) is outside the window, which is \(Int(win.frame.width))x\(Int(win.frame.height)); nothing was done", ko: "좌표 (\(p.x), \(p.y)) 가 창 크기 \(win.frame.width)x\(win.frame.height) 밖입니다") }
    }
    private func post(_ type: CGEventType, _ p: CGPoint, _ b: Button = .left, state: Int64 = 1, phase: Int64 = 3, subtype: Int64 = 0, mods: CGEventFlags = []) throws {
        let off = p.x < 0
        let screen = off ? p : CGPoint(x: win.frame.minX + p.x, y: win.frame.minY + p.y)
        guard let e = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: screen, mouseButton: b.cg) else { throw VMError("macOS could not create the mouse event; try again", ko: "마우스 이벤트를 만들지 못했습니다") }
        let set = Sky.setInt!
        set(e, 0, phase); set(e, 1, state)
        set(e, 3, type == .mouseMoved ? 0 : Int64(b.cg.rawValue)); set(e, 7, subtype)
        route(e)
        Sky.setLoc!(e, p)
        e.flags = mods; if !off, type == b.down || type == b.up { KeyShield.shared.brace() }
        Hover.quiet(win.pid) { Sky.postToPid!(win.pid, e) }
        if !off { onMark?(type == b.down ? .down(b) : type == b.up ? .up : .move(screen)) }
    }
    private func route(_ e: CGEvent) {
        let set = Sky.setInt!
        set(e, 40, Int64(win.pid)); for f in [51, 91, 92] as [UInt32] { set(e, f, Int64(win.id)) }
        set(e, 58, group)
    }
    /// 대상 앱이 클릭을 받을 준비를 시킨다. 비활성이 된 Chromium 창은 첫 클릭을 삼키므로 화면 밖 클릭(primer)을 대신 삼키게 한다.
    /// 필요 없을 때 보내면 0.5초 뒤에야 처리되어 다른 클릭의 누름과 뗌 사이에 끼어들고, 그 클릭이 사라진다(실측). 그래서 창이 깨어 있으면 보내지 않는다.
    /// 같은 창을 방금 눌렀으면 이미 준비된 상태라 건너뛴다.
    private static var warm: (id: UInt32, front: pid_t?, at: Date)?
    static func cool() { warm = nil }
    static func isWarm(_ id: UInt32) -> Bool {
        guard let w = warm, w.id == id, Date().timeIntervalSince(w.at) < 0.8 else { return false }
        return w.front == Sky.front()?.pid
    }
    private func prepare(_ p: CGPoint, primer: Bool, quick: Bool = false, fast: Bool = false) throws {
        group += 1
        if quick { try post(.mouseMoved, p, state: 0, phase: 2, subtype: 3); sleep(fast ? 1 : 5); return }
        Sky.tell(window: win.id, active: true, pid: win.pid); sleep(20)
        try post(.mouseMoved, p, state: 0, phase: 2, subtype: 3); sleep(5)
        if primer { try rouse() }
    }
    /// 잠든 창을 깨운다. 이미 깨어 있던 크롬은 primer 를 0.5초쯤 뒤에 "바깥 클릭" 으로 처리해, 방금 펼친 드롭다운이나 팝업을 닫아 버린다(실측 5번 중 5번).
    /// 깨어 있는지 밖에서 알 수 없으므로, 크롬 계열에서는 그 클릭이 지나간 뒤에 진짜 동작을 한다. 창이 깨어 있는 동안은 다시 기다리지 않는다.
    func rouse() throws {
        guard !Sky.awake(win.id) else { return }
        try prime(); Sky.woke(win.id, win.pid)
        if Access.isBrowser(win) { sleep(max(0, 0.65 - Date().timeIntervalSince(Self.primedAt)) * 1000) }
    }
    /// 창 밖(-1,-1) 클릭. 아무것도 누르지 않지만 앱이 이 창을 쓰는 중인 창으로 여기게 한다.
    private static var primedAt = Date.distantPast
    func prime() throws {
        Self.primedAt = Date()
        let o = CGPoint(x: -1, y: -1)
        try post(.leftMouseDown, o, phase: 1, subtype: 3); sleep(1)
        try post(.leftMouseUp, o, phase: 2, subtype: 3); sleep(30)
    }
    func move(_ p: CGPoint) throws { try check(p); group += 1; try post(.mouseMoved, p, state: 0, phase: 2) }
    /// fast 는 일반 앱에서 잇달아 누를 때만 쓴다. 웹에서는 페이지가 따라오지 못해 바로 읽으면 옛 화면이 나온다.
    /// latest 는 누르기 바로 직전의 위치. 준비하는 동안 요소가 밀렸을 수 있다.
    func click(_ q: CGPoint, _ b: Button = .left, count: Int = 1, mods: CGEventFlags = [], primer: Bool, quick: Bool = false, fast: Bool = false, latest: (() throws -> CGPoint)? = nil) throws {
        try check(q); try prepare(q, primer: primer, quick: quick, fast: fast)
        let p = try latest?() ?? q
        if p != q { try check(p); try post(.mouseMoved, p, state: 0, phase: 2, subtype: 3); sleep(5) }
        let late = Date().timeIntervalSince(Self.primedAt)   // 늦게 처리되는 primer 가 지나갈 때까지 누르지 않는다
        if !fast, late > 0.44, late < 0.55 { sleep((0.55 - late) * 1000) }
        for i in 1...max(1, min(count, 3)) {
            try post(b.down, p, b, state: Int64(i), mods: mods); sleep(quick && fast ? 5 : 20)
            try post(b.up, p, b, state: Int64(i), mods: mods); sleep(quick ? (fast ? 1 : 10) : 20)
        }
        Self.warm = (win.id, Sky.front()?.pid, Date())
    }
    func drag(_ path: [CGPoint], _ b: Button = .left, ms: Double = 400, mods: CGEventFlags = [], primer: Bool, stop: () -> Bool = { false }) throws {
        guard path.count >= 2 else { throw VMError("drag needs at least two points", ko: "드래그는 점이 둘 이상 필요합니다") }
        try path.forEach(check); try prepare(path[0], primer: primer)
        try post(b.down, path[0], b, mods: mods); sleep(40)
        let steps = 20
        for (a, z) in zip(path, path.dropFirst()) { for i in 1...steps {
            // 그만두라고 하면 잡은 자리로 되돌려 놓는다. 그 자리에서 떼면 엉뚱한 곳에 놓인다
            if stop() { try post(b.drag, path[0], b, mods: mods); sleep(20); try post(b.up, path[0], b, mods: mods); throw VMError("cancelled; the drag was let go where it started") }
            let t = Double(i) / Double(steps)
            try post(b.drag, CGPoint(x: a.x + (z.x - a.x) * t, y: a.y + (z.y - a.y) * t), b, mods: mods)
            sleep(ms / Double(steps * (path.count - 1)))
        } }
        sleep(50); try post(b.up, path.last!, b, mods: mods)
    }
    func scroll(_ p: CGPoint, dx: Int32, dy: Int32, mods: CGEventFlags = [], stop: () -> Bool = { false }) throws {
        try check(p); group += 1
        try post(.mouseMoved, p, state: 0, phase: 2); sleep(15)
        var y = dy, x = dx
        while y != 0 || x != 0 {
            if stop() { throw VMError("cancelled after scrolling \(abs(dy - y) + abs(dx - x)) of \(abs(Int(dy)) + abs(Int(dx))) pixels") }
            let sy = max(-60, min(60, y)), sx = max(-60, min(60, x)); y -= sy; x -= sx
            guard let e = CGEvent(scrollWheelEvent2Source: src, units: .pixel, wheelCount: 2, wheel1: sy, wheel2: sx, wheel3: 0) else { throw VMError("macOS could not create the scroll event; try again", ko: "스크롤 이벤트를 만들지 못했습니다") }
            e.location = CGPoint(x: win.frame.minX + p.x, y: win.frame.minY + p.y)
            route(e); Sky.setLoc!(e, p); e.flags = mods
            Sky.postToPid!(win.pid, e); if sy != 0 { onMark?(.scroll(screen(p), up: sy > 0)) }; sleep(16)
        }
    }
    func release() { Sky.tell(window: win.id, active: false) }
}
