// hide 번들아이디: 앱을 숨긴다.  hide front 번들아이디: 그 앱이 맨 앞이면 0, 아니면 1 로 끝난다
import Cocoa
let a = CommandLine.arguments
if a[1] == "front" { exit(NSWorkspace.shared.frontmostApplication?.bundleIdentifier == a[2] ? 0 : 1) }
NSRunningApplication.runningApplications(withBundleIdentifier: a[1]).first?.hide(); usleep(300_000)
