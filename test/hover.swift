// 호버 시험 창. 웹 페이지(WebKit) 위에 올리면 색이 바뀌고 하위 메뉴가 뜨는 상자가 있고, 페이지가 받은 것을 모두 적는다. 항상 다른 창들 뒤에 깔린다.
// native 를 주면 대신 추적 영역만 있는 일반 창을 띄운다. 이 창은 처음부터 모든 이동을 받고, 같은 앱에 작은 창이 하나 더 있다.
import Cocoa
import WebKit
setvbuf(stdout, nil, _IOLBF, 0)
class H: NSObject, WKScriptMessageHandler { func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { print("JS \(m.body)") } }
class N: NSView {
    override var isFlipped: Bool { true }
    override func updateTrackingAreas() { super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea); addTrackingArea(NSTrackingArea(rect: NSRect(x: 100, y: 80, width: 160, height: 80), options: [.mouseEnteredAndExited, .activeAlways], owner: self)) }
    override func mouseEntered(with e: NSEvent) { print("NATIVE entered") }
    override func mouseExited(with e: NSEvent) { print("NATIVE exited") }
}
let app = NSApplication.shared; app.setActivationPolicy(.accessory)
let w = NSWindow(contentRect: NSRect(x: 260, y: 260, width: 500, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
if CommandLine.arguments.contains("native") {
    w.title = "vmouse-hover-native"; w.acceptsMouseMovedEvents = true; w.contentView = N(frame: NSRect(x: 0, y: 0, width: 500, height: 300))
    let side = NSWindow(contentRect: NSRect(x: 800, y: 260, width: 160, height: 120), styleMask: [.titled], backing: .buffered, defer: false); side.title = "side"; side.orderBack(nil)
} else {
    w.title = "vmouse-hover"
    let cfg = WKWebViewConfiguration(), h = H(); cfg.userContentController.add(h, name: "log")
    let v = WKWebView(frame: NSRect(x: 0, y: 0, width: 500, height: 300), configuration: cfg); w.contentView = v
    v.loadHTMLString("""
    <!doctype html><meta charset=utf8><style>body{margin:0;font:14px sans-serif}#hov{position:absolute;left:100px;top:80px;width:160px;height:80px;background:#fc9}#hov:hover{background:#0a0}#menu{display:none;position:absolute;left:100px;top:170px}#hov:hover+#menu{display:block}</style>
    <div id=hov>hover me</div><div id=menu>submenu shown</div>
    <script>const L=s=>webkit.messageHandlers.log.postMessage(s);
    hov.onmouseenter=e=>setTimeout(()=>L('enter trusted='+e.isTrusted+' menu='+getComputedStyle(menu).display),30);hov.onmouseleave=()=>L('leave');document.onmousedown=e=>L('down '+e.clientX+','+e.clientY);L('ready')</script>
    """, baseURL: nil)
}
w.orderBack(nil)
print("window=\(w.windowNumber) pid=\(getpid())")
app.run()
