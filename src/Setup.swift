// 응용 프로그램 폴더에서 vmouse.app 을 직접 열었을 때 뜨는 안내. 권한 상태를 보여 주고, AI 에 등록하는 명령을 복사해 준다.
import Cocoa

func runSetup() -> Never {
    let app = NSApplication.shared; app.setActivationPolicy(.accessory)
    let bin = Bundle.main.executablePath ?? CommandLine.arguments[0], readOnly = (try? Bundle.main.bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly == true
    let moved = !bin.contains("/AppTranslocation/") && !readOnly   // 받은 dmg 안에서 바로 열면 dmg 를 닫을 때 경로가 사라진다
    let add = "claude mcp add --scope user vmouse -- \"\(bin)\" mcp"
    let keys = CGPreflightPostEventAccess(), screen = CGPreflightScreenCaptureAccess(), a = NSAlert()
    a.messageText = "vmouse \(version)"
    if !moved { a.informativeText = "Finder 에서 vmouse.app 을 응용 프로그램 폴더로 끌어 옮긴 뒤 다시 여세요. 지금은 받은 파일 안이나 임시 위치에서 열려 있어 등록해도 곧 사라집니다."; a.addButton(withTitle: "닫기"); app.activate(ignoringOtherApps: true); a.runModal(); exit(0) }
    a.informativeText = "창을 띄워 두는 앱이 아니라 AI 가 부를 때만 켜집니다. 아래 명령을 터미널에 붙여 넣어 Claude Code 에 등록하세요.\n\n\(add)\n\n손쉬운 사용: \(keys ? "켜짐" : "꺼짐")\n화면 기록: \(screen ? "켜짐" : "꺼짐")\n\n터미널에서 쓰면 vmouse 대신 그 터미널 앱에 권한을 켜야 합니다."
    a.addButton(withTitle: "명령 복사"); a.addButton(withTitle: "닫기"); if !(keys && screen) { a.addButton(withTitle: "권한 켜기") }
    app.activate(ignoringOtherApps: true)
    switch a.runModal() {
    case .alertFirstButtonReturn: NSPasteboard.general.clearContents(); NSPasteboard.general.setString(add, forType: .string); exit(0)
    case .alertThirdButtonReturn:
        if !keys { _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) }
        if !screen { CGRequestScreenCaptureAccess() }; exit(0)
    default: exit(0)
    }
}
