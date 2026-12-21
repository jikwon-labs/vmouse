// 사용자의 키보드를 지킨다. 초점이 사용자의 자리를 벗어난 동안 친 글자는 맥에 넘기지 않고 쥐고 있다가, 되돌린 뒤 친 순서 그대로 넣는다.
// 되돌리기만 해서는 그 틈(수 ms~수십 ms)에 친 글자가 다른 앱으로 들어간다.
// AI 가 동작하는 동안과 그 뒤 몇 초만 켜 둔다. 권한을 끈 순간 이런 감시가 켜져 있으면 맥의 입력이 멈출 수 있기 때문이다. 글자는 저장하지도 기록하지도 않는다.
import Cocoa

final class KeyShield {
    static let shared = KeyShield()
    private static let mark = Int64(0x766D_6F75) << 24 | Int64(getpid() & 0xFFFFFF)   // 우리가 되돌려 넣은 키 표시. 다른 AI 의 vmouse 도 켜져 있을 수 있어 프로세스마다 다르다
    private let lock = NSLock(); private var tap: CFMachPort?, loop: CFRunLoop?
    private var held: [CGEvent] = [], flying = 0, flownAt = Date.distantPast, stolen: () -> Bool = { false }, alarm: () -> Void = {}, overdue: () -> Void = {}
    /// 글자를 쥐는 최대 시간. 되돌리는 쪽이 멈추거나 끝나 버려도 이보다 오래 키보드가 먹통이 되지 않는다.
    static let cap = 0.25
    private let turn = NSLock(); private weak var owner: AnyObject?
    private(set) var saved = 0
    /// 사용자가 앱을 바꾸거나 여는 단축키를 친 때.
    private(set) var hotkey = Date.distantPast
    /// 사용자가 마지막으로 글자를 친 때. 맥이 알려 주는 시각은 1초 가까이 늦게 바뀔 때가 있다.
    private(set) var typed = Date.distantPast
    /// 사용자가 Enter 를 친 때. 쓰던 앱에서 다른 앱을 여는 일일 수 있다.
    private(set) var enter = Date.distantPast
    /// AI 가 누르는 순간에는 앱이 곧바로 앞으로 나올 수 있다. 이미 넘긴 글자는 되찾을 수 없으므로(5ms 차이로 사라지는 것을 실측) 그 직전부터 0.08초는 일단 쥔다.
    /// 잇달아 눌러도 글자 하나를 0.1초 넘게 붙잡지 않는다.
    func brace() { lock.withLock { braced = Date().addingTimeInterval(0.08) } }
    var bracing: Bool { lock.withLock { Date() < braced && Date().timeIntervalSince(heldAt) < 0.1 } }
    private var braced = Date.distantPast, heldAt = Date.distantPast
    var holding: Bool { lock.withLock { !held.isEmpty } }

    /// stolen 은 지금 글자가 엉뚱한 곳으로 가는지, alarm 은 되돌리는 쪽을 깨우는 것, overdue 는 cap 을 넘겨 쥐고 있을 때 글자를 내보내는 것.
    func up(_ who: AnyObject, _ stolen: @escaping () -> Bool, _ alarm: @escaping () -> Void, _ overdue: @escaping () -> Void) {
        turn.lock(); defer { turn.unlock() }
        owner = who; lock.withLock { self.stolen = stolen; self.alarm = alarm; self.overdue = overdue }; guard tap == nil else { return }
        let mask: CGEventMask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(0) { $0 | (1 << $1.rawValue) }
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, e, me in
            Unmanaged<KeyShield>.fromOpaque(me!).takeUnretainedValue().see(type, e)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = t; let ready = DispatchSemaphore(value: 0)
        let th = Thread { [self] in
            loop = CFRunLoopGetCurrent(); CFRunLoopAddSource(loop, CFMachPortCreateRunLoopSource(nil, t, 0), .commonModes)
            // 새 글자가 오지 않아도 오래 쥔 글자를 내보낸다
            CFRunLoopAddTimer(loop, CFRunLoopTimerCreateWithHandler(nil, CFAbsoluteTimeGetCurrent() + 0.03, 0.03, 0, 0) { [self] _ in expire() }, .commonModes)
            ready.signal(); CFRunLoopRun()
        }
        th.qualityOfService = .userInteractive; th.start(); ready.wait()
    }
    /// 그사이 다음 동작이 이어받았으면 끄지 않는다.
    func down(_ who: AnyObject) {
        turn.lock(); defer { turn.unlock() }
        guard let t = tap, owner === who else { return }; owner = nil
        for _ in 0..<50 where lock.withLock({ flying > 0 }) { usleep(2_000) }
        CGEvent.tapEnable(tap: t, enable: false); CFMachPortInvalidate(t); if let loop { CFRunLoopStop(loop) }; tap = nil; loop = nil
        lock.withLock { flying = 0; stolen = { false }; alarm = {}; overdue = {} }
        release()   // 쥔 채로 끄면 다음 동작이 켤 때까지 글자가 묶여 있다가 한꺼번에 들어간다
    }
    /// cap 을 넘겨 쥐고 있으면 내보낸다. 얼마나 쥐었는지는 글자 없이 기록해 둔다.
    private func expire() {
        let (age, n, out) = lock.withLock { (held.isEmpty ? 0 : Date().timeIntervalSince(heldAt), held.count, overdue) }
        guard age > Self.cap else { return }
        Self.note(String(format: "held %d keys %.2fs", n, age)); out()
        if lock.withLock({ !held.isEmpty && Date().timeIntervalSince(heldAt) > Self.cap * 4 }) { release() }   // 내보내는 쪽마저 막혀 있을 때
    }
    /// 키를 오래 쥔 일을 남긴다. 어떤 글자였는지는 적지 않는다.
    static func note(_ s: String) {
        let path = Turn.dir + "vmouse-keys.log", line = "\(ISO8601DateFormatter().string(from: Date())) pid=\(getpid()) \(s)\n"
        if let h = FileHandle(forWritingAtPath: path) ?? (FileManager.default.createFile(atPath: path, contents: nil) ? FileHandle(forWritingAtPath: path) : nil) {
            h.seekToEndOfFile(); if h.offsetInFile > 1_000_000 { h.truncateFile(atOffset: 0) }; h.write(Data(line.utf8)); try? h.close()
        }
    }
    private func see(_ type: CGEventType, _ e: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(e)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { if let tap { CGEvent.tapEnable(tap: tap, enable: true) }; return pass }
        if e.getIntegerValueField(.eventSourceUserData) == Self.mark { lock.withLock { flying -= 1 }; return pass }
        if type == .keyDown { typed = Date(); let k = CGKeyCode(e.getIntegerValueField(.keyboardEventKeycode)); if Self.switches(k, e.flags) { hotkey = Date() }; if k == 36 || k == 76 { enter = Date() } }
        let (check, wake, waiting) = lock.withLock { () -> (() -> Bool, () -> Void, Bool) in
            if Date().timeIntervalSince(flownAt) > 0.3 { flying = 0 }
            return (stolen, alarm, !held.isEmpty || flying > 0 || (type == .keyDown && Date() < braced)) }
        // 앞서 쥔 글자가 있으면 순서가 바뀌지 않게 뒤에 세운다. 보조키만 누른 것은 혼자서 초점을 되찾지 않는다
        guard waiting || (type != .flagsChanged && type != .keyUp && check()), let c = e.copy() else { return pass }
        lock.withLock { if held.isEmpty { heldAt = Date() }; held.append(c); if type == .keyDown { saved += 1 } }; wake(); return nil
    }
    /// 초점이 사용자의 자리로 돌아온 뒤에 부른다. 쥔 글자를 순서대로 넣는다.
    func release() {
        lock.withLock {
            if Date().timeIntervalSince(flownAt) > 0.3 { flying = 0 }
            guard !held.isEmpty, flying <= 0 else { return }
            flying = held.count; flownAt = Date()
            for e in held { e.setIntegerValueField(.eventSourceUserData, value: Self.mark); e.post(tap: .cgSessionEventTap) }; held = []
        }
    }
    /// 끝내 되돌리지 못했을 때. 엉뚱한 앱에 들어가느니 사용자가 쓰던 앱에 바로 보낸다.
    func hand(to pid: pid_t) { lock.withLock { for e in held { e.postToPid(pid) }; held = [] } }
    /// 앱을 바꾸거나 여는 데 쓰는 조합인지. ⌘C, ⌥← 처럼 글을 쓰며 치는 것은 아니다.
    static func switches(_ k: CGKeyCode, _ f: CGEventFlags) -> Bool {
        let cmd = f.contains(.maskCommand), alt = f.contains(.maskAlternate), ctrl = f.contains(.maskControl)
        if cmd, [48, 50, 49].contains(k) { return true }   // tab, `, space
        if [51, 117, 123, 124, 125, 126, 115, 119].contains(k) { return ctrl && k >= 123 }   // ⌃화살표는 데스크탑 옮기기
        return [cmd, alt, ctrl].filter { $0 }.count >= 2 || (alt && k == 49)
    }
}
