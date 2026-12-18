// extra.py 가 띄우는 앱: 늦게 바뀌는 글자, 스스로 접히는 창, 자판 바꾸기. 실행 파일 옆의 wait.txt 에 초를 적으면 그만큼 뒤에야 창을 띄우고 앞으로 나온다
import Cocoa
import Carbon.HIToolbox
let a = CommandLine.arguments
if a.count > 1, a[1] == "keyboard" {   // keyboard: 지금 자판, keyboard ID: 바꾸기, keyboard ID off: 끄기
    func id(_ s: TISInputSource) -> String { Unmanaged<CFString>.fromOpaque(TISGetInputSourceProperty(s, kTISPropertyInputSourceID)!).takeUnretainedValue() as String }
    guard a.count > 2 else { print(id(TISCopyCurrentKeyboardInputSource().takeRetainedValue())); exit(0) }
    guard let s = (TISCreateInputSourceList([kTISPropertyInputSourceID: a[2]] as CFDictionary, true)?.takeRetainedValue() as? [TISInputSource])?.first else { exit(1) }
    if a.count > 3 { TISDisableInputSource(s) } else { TISEnableInputSource(s); TISSelectInputSource(s) }
    exit(0)
}
let app = NSApplication.shared; app.setActivationPolicy(.regular)
let w = NSWindow(contentRect: NSRect(x: 300, y: 300, width: 420, height: 200), styleMask: [.titled, .miniaturizable], backing: .buffered, defer: false); w.title = "extra"; w.isReleasedWhenClosed = false
let state = NSTextField(labelWithString: "상태 처음"); state.frame = NSRect(x: 20, y: 20, width: 280, height: 24)
class T: NSObject {
    @objc func late() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { state.stringValue = "상태 바뀜" } }
    @objc func fold() { w.miniaturize(nil) }
}
let t = T()
for (i, (n, s)) in [("바꾸기", #selector(T.late)), ("접기", #selector(T.fold))].enumerated() { let b = NSButton(title: n, target: t, action: s); b.frame = NSRect(x: 20 + 140 * i, y: 80, width: 120, height: 30); w.contentView!.addSubview(b) }
w.contentView!.addSubview(state)
let wait = (try? String(contentsOfFile: (Bundle.main.executablePath! as NSString).deletingLastPathComponent + "/wait.txt", encoding: .utf8)).flatMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
if let wait { DispatchQueue.main.asyncAfter(deadline: .now() + wait) { NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil) } } else { w.orderFrontRegardless() }
app.run()
