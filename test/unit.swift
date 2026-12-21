// 창을 띄우지 않고 확인할 수 있는 것들. 사용자의 화면과 포커스를 건드리지 않는다. 실제 기록 대신 VMOUSE_DATA 폴더를 쓴다.
import Cocoa
import Carbon.HIToolbox

@main struct Unit {
    static var bad = 0
    static func ok(_ n: String, _ c: Bool, _ i: String = "") { print(c ? "통과" : "실패", n, c ? "" : i); if !c { bad += 1 } }
    static func fails(_ word: String, _ f: () throws -> Void) -> Bool { do { try f(); return false } catch { return "\(error)".contains(word) } }
    static func main() throws {
        guard ProcessInfo.processInfo.environment["VMOUSE_DATA"] != nil else { print("실패 VMOUSE_DATA 가 필요합니다"); exit(1) }
        // 긴 주소 줄이기
        let w = Win(id: 1, pid: 0, app: "Chrome", title: "상품", frame: CGRect(x: 0, y: 0, width: 900, height: 700), layer: 0, onScreen: true), url = "https://service.shopby.co.kr/product/list?params=" + String(repeating: "%7B%22a%22", count: 500)
        let r = Access.Reading(web: ["상품정보 조회/수정 | " + url]), out = Access.describe(r, w, query: "", limit: 250)
        ok("긴 주소는 줄인다", out.count < 400 && out.contains("service.shopby.co.kr/product/list") && out.contains("more characters"), out)
        ok("짧은 주소는 그대로", Access.describe(.init(web: ["홈 | https://a.kr/b?c=1"]), w, query: "", limit: 9).hasSuffix("홈 | https://a.kr/b?c=1"))
        ok("사이트 확인은 원래 주소로", Access.site(r) == "service.shopby.co.kr")
        // 허락 버튼 이름
        for n in ["보내기", "삭제", "Send", "로그인", "주문 취소", "예약 취소", "방문 기록 지우기", "휴지통 비우기", "장바구니 비우기", "기기 제거", "차단", "회원가입", "강제 종료", "결제 내역 삭제", "게시물 삭제", "Cancel order", "Cancel my subscription", "Confirm order", "Clear history", "Replace", "Sign up", "Restart", "Shut Down", "Revoke access", "Force push", "등록", "공유하기", "댓글", "Share", "Invite", "Commit changes"] { ok("묻는 이름 \(n)", Risk.asks(n, "Button")) }
        for n in ["전체 화면 나가기", "저장", "Sender", "취소", "Cancel", "게시판", "자유 게시판", "게시글 목록", "동의어", "삭제됨", "로그인 상태 유지", "배포 기록", "결제 내역", "구매 내역 보기", "허용 안 함", "전송 속도", "Blog post", "Remove filter", "Reset zoom", "상품 등록 안내", "공유 폴더", "Share of market", "Comments", "지우개", "비우기", "Clear"] { ok("안 묻는 이름 \(n)", !Risk.asks(n, "Button")) }
        // 전수조사에서 묻지 않던 이름들
        let asks = "Login|Logout|Signin|Signup|Confirm payment|Place bid|Check out|Terminate instance|Drop table|Drop database|Destroy|Run query|Make public|Grant access|Wipe device|Format disk|Move to Bin|Sell|Sign document|Upgrade plan|Accept all|End call|Start free trial|Repost|주문확정|바로주문|예약확정|매수하기|매도주문|청약하기|입찰하기|결재|결재요청|서명하기|계약하기|납부하기|신청하기|수강신청|영구폐기|재시작|다시시작|세션종료|권한부여|저장하지않음|추방|강퇴|전달하기|공개전환|접수하기|연동해제|구독해제|수락|친구추가|다지우기|비밀번호변경|送信|削除|購入|支払う|注文を確定する|ログイン|公開|发送|删除|购买|支付|登录|提交|傳送|刪除|Enviar|Eliminar|Comprar|Löschen|Senden|Kaufen|Supprimer|Envoyer|Acheter|Отправить"
        for n in asks.components(separatedBy: "|") { ok("묻는 이름 \(n)", Risk.asks(n, "Button")) }
        for n in "확인|다음|닫기|검색|적용|완료|폐기물 안내|결재 내역|입찰 공고|매수 수량|암호화|送信済み|削除済み|已发送|Check out our blog|OK|Next|Close|Apply|Confirm|Search|Order history|Login page|New|Edit|Settings|Copyright|Address|Signal".components(separatedBy: "|") { ok("안 묻는 이름 \(n)", !Risk.asks(n, "Button")) }
        ok("링크와 메뉴 이름은 흔한 말로 묻지 않는다", !Risk.asks("공유", "Link") && !Risk.asks("신청", "Link") && Risk.asks("삭제", "Link") && !Risk.asks("복사하기", "MenuItem"))
        // 칸의 쓰임새
        ok("터미널 칸", ["Terminal 1, zsh", "터미널 1", "Terminal input", "terminal", "터미널 2, bash"].allSatisfy(Focus.isTerminal) && !["Terminal size", "터미널 주소", "Terminals", "단말기"].contains(where: Focus.isTerminal))
        ok("비밀 칸", ["비밀번호", "비밀번호 확인", "Password", "카드번호", "Card number", "CVC", "인증번호 6자리", "주민등록번호", "One-time code", "Wi-Fi 암호"].allSatisfy(Focus.isSecret), "")
        ok("비밀 칸이 아닌 것", !["비밀번호 찾기", "암호화 방식", "이메일", "카드 이름", "Pinterest", "Shipping", "Search passwords", "전화번호", "주문 번호"].contains(where: Focus.isSecret))
        // 이름의 빈칸
        ok("눈에 안 보이는 글자", Access.clean("장바구니\u{A0}담기") == "장바구니 담기" && Access.clean("두 칸\u{200B}이름") == "두 칸이름" && Access.clean("  윗줄\n아랫줄 ") == "윗줄 아랫줄" && Access.clean("\u{1F468}\u{200D}\u{1F469} 가족") == "\u{1F468}\u{200D}\u{1F469} 가족" && Access.clean("그대로") == "그대로")
        // 그림 크기
        func fits(_ w: CGFloat, _ h: CGFloat, _ t: CGFloat = 1) -> Bool { let k = fit(w, h, upTo: t), x = w * k, y = h * k; return k > 0.1 && max(x, y) <= 1568 && (x / 28).rounded(.up) * (y / 28).rounded(.up) <= 1568 }
        ok("그림 크기", fit(900, 700) == 1 && fit(1512, 982) < 1 && fits(1512, 982) && fits(3440, 1440) && fits(200, 1400) && fit(100, 100, upTo: 3) == 3 && fits(500, 500, 3) && fit(1500, 1500, upTo: 3) < 1)
        // 자판마다 다른 자리
        func board(_ id: String) -> Data? {
            let l = TISCreateInputSourceList([kTISPropertyInputSourceID as String: id] as CFDictionary, true)?.takeRetainedValue() as? [TISInputSource]
            return l?.first.flatMap { TISGetInputSourceProperty($0, kTISPropertyUnicodeKeyLayoutData) }.map { Unmanaged<CFData>.fromOpaque($0).takeUnretainedValue() as Data }
        }
        func at(_ id: String, _ k: String, _ shift: Bool = false) -> String { guard let d = board("com.apple.keylayout." + id) else { return "자판 없음" }; return (try? Keys.place(k, shift: shift, base: Keys.codes[k]!, in: d)).map { "\($0.code)\($0.shift ? " shift" : "")" } ?? "거절" }
        for (id, k, s, want) in [("ABC", "z", false, "6"), ("ABC", "/", true, "44 shift"), ("French", "z", false, "13"), ("French", "w", false, "6"), ("French", "a", false, "12"), ("French", "q", false, "0"), ("French", "1", false, "18 shift"), ("German", "z", false, "16"), ("German", "y", false, "6"), ("German", "/", true, "27 shift"), ("Dvorak", "s", false, "41"), ("DVORAK-QWERTYCMD", "s", false, "1"), ("Russian", "s", false, "1")] {
            let got = at(id, k, s); if got == "자판 없음" { print("이 맥에 없는 자판:", id) } else { ok("\(id) 자판의 \(s ? "⇧" : "")\(k)", got == want, got) }
        }
        ok("가리고 찾은 위험한 말", Risk.gist("결제 내역 삭제하기", 24).contains("삭제"), Risk.gist("결제 내역 삭제하기", 24))
        // AI 가 준 값
        func tidy(_ n: String, _ a: [String: Any]) -> [String: Any] { (try? Args.tidy(n, a)) ?? ["거절": true] }
        ok("터무니없이 큰 수 거절", ["count", "element", "x", "window_id"].allSatisfy { k in fails("normal range") { _ = try Args.tidy("click", ["x": 1, "y": 1].merging([k: 1e30]) { $1 }) } } && fails("normal range") { _ = try Args.tidy("drag", ["from_element": 1, "to_element": Double.infinity]) })
        ok("글자로 적은 숫자", tidy("click", ["element": "[12]", "window_id": "7"])["element"] as? NSNumber == 12)
        ok("버튼 이름의 대소문자", tidy("click", ["find": "a", "button": "Right"])["button"] as? String == "right" && fails("button must be") { _ = try Args.tidy("click", ["find": "a", "button": "오른쪽"]) })
        ok("글자로 적은 보조키", tidy("click", ["find": "a", "modifiers": "cmd+shift"])["modifiers"] as? [String] == ["cmd", "shift"] && fails("hyper") { _ = try Args.tidy("click", ["find": "a", "modifiers": ["hyper"]]) })
        ok("묶음의 잘못된 동작을 먼저 찾기", fails("step 2") { _ = try Args.tidy("steps", ["steps": [["action": "click", "find": "a"], ["action": "type", "find": "b"]]]) })
        ok("모르는 값 거절", fails("no argument \"selector\"") { _ = try Args.tidy("click", ["selector": "a"]) } && fails("no argument \"foo\"") { _ = try Args.tidy("steps", ["steps": [["action": "click", "find": "a", "foo": 1]]]) } && fails("app must be text") { _ = try Args.tidy("read", ["app": ["a"]]) })
        ok("참과 거짓", tidy("type", ["text": "a", "replace": "yes"])["replace"] as? Bool == true && tidy("type", ["text": "a", "replace": "false"])["replace"] as? Bool == false && fails("true or false") { _ = try Args.tidy("type", ["text": "a", "replace": "네"]) })
        ok("영역과 경로의 모양", fails("region must") { _ = try Args.tidy("screenshot", ["region": [1, 2, 3]]) } && fails("region must") { _ = try Args.tidy("screenshot", ["region": "0,0,1,1"]) } && fails("path must") { _ = try Args.tidy("drag", ["path": [[1, 2]]]) } && (tidy("screenshot", ["region": ["1", 2, 3, 4]])["region"] as? [NSNumber])?.count == 4)
        ok("횟수", fails("1 to 3") { _ = try Args.tidy("click", ["find": "a", "count": 9]) } && fails("1 to 30") { _ = try Args.tidy("key", ["key": "down", "count": 99]) } && tidy("key", ["key": "down", "count": 30])["count"] as? NSNumber == 30)
        ok("글자로 적은 묶음", (tidy("steps", ["steps": "[{\"action\":\"click\",\"find\":\"a\"}]"])["steps"] as? [[String: Any]])?.count == 1 && (tidy("steps", ["steps": ["action": "click", "find": "a"]])["steps"] as? [[String: Any]])?.count == 1 && fails("list of actions") { _ = try Args.tidy("steps", ["steps": "눌러줘"]) })
        ok("동작에 적은 앱", tidy("steps", ["steps": [["action": "click", "find": "a", "app": "메모"]]])["app"] as? String == "메모" && fails("step 2 names another app") { _ = try Args.tidy("steps", ["app": "메모", "steps": [["action": "click", "find": "a"], ["action": "click", "find": "b", "app": "메일"]]]) })
        ok("종류의 다른 이름", Args.role("AXButton") == "Button" && Args.role("버튼") == "Button" && Args.role("text field") == "TextField" && Args.role("Link") == "Link" && Args.role("AXPopUpButton") == "PopUpButton" && tidy("click", ["find": 7])["find"] as? String == "7")
        ok("이름으로 끌기와 자리 없는 스크롤", tidy("drag", ["from": "a", "to": "b"])["거절"] == nil && tidy("scroll", ["app": "메모", "dy": -100])["거절"] == nil && fails("drag needs") { _ = try Args.tidy("drag", ["from": "a"]) })
        ok("저장한 작업이 속에서 쓰는 값", tidy("steps", ["patient": true, "window_id": 3, "steps": [["action": "click", "find": "a"]]])["patient"] as? Bool == true)
        func key(_ k: String, _ m: [String] = []) -> String { (try? Keys.parse(k, m)).map { ($0.mods.sorted() + [$0.key]).joined(separator: " ") } ?? "모름" }
        for (k, want) in [("cmd+s", "cmd s"), ("cmd+shift+P", "cmd shift p"), ("cmd++", "cmd shift ="), ("cmd+?", "cmd shift /"), ("cmd+}", "cmd shift ]"), ("+", "shift ="), ("⌘S", "cmd s"), ("page_down", "pagedown"), ("ArrowDown", "down"), ("enter", "enter"), ("-", "-"), ("cmd+-", "cmd -"), ("없는키", "모름")] { ok("키 \(k)", key(k) == want, key(k)) }
        ok("보조키를 따로 준 것과 합치기", key("cmd+?", ["cmd"]) == "cmd shift /")
        // 같은 줄의 글자로 고르는 동작의 저장과 기록
        let step: [String: Any] = ["action": "click", "find": "수정", "role": "Button", "near": "양말"]
        _ = try Routine.save("수정", blocks: [["app": "Chrome", "steps": [step]]], last: 1, inputs: ["상품": "양말"], expect: nil)
        let got = try Routine.load("수정", ["상품": "모자"]).blocks[0]["steps"] as! [[String: Any]]
        ok("줄의 글자를 매번 다른 값으로", got[0]["near"] as? String == "모자" && got[0]["find"] as? String == "수정", "\(got)")
        ok("기록에 어느 줄인지 남는다", Journal.phrase("click", step) == "'양말' 줄의 '수정' 누르기", Journal.phrase("click", step) ?? "")
        ok("줄이 없으면 예전 그대로", Journal.phrase("click", ["find": "수정"]) == "'수정' 누르기")
        ok("모르는 번호는 저장하지 않는다", Routine.remember("click", ["element": 999_999], w).block == nil)
        ok("좌표는 저장하지 않는다", Routine.remember("click", ["x": 1, "y": 2], w).why.contains("x and y"))
        ok("이상한 이름 거절", fails("routine name") { _ = try Routine.load("../밖", [:]) })
        // 카드의 글자와 버튼이 한 줄로 늘어선 페이지
        ok("버튼 앞 글자 나누기", Access.deal([["빨간 컵"], ["파란 컵"], []], 1) == ["파란 컵"])
        ok("버튼 뒤 글자 나누기", Access.deal([[], ["빨간 컵"], ["파란 컵"]], 0) == ["빨간 컵"])
        ok("앞뒤에 다 있으면 안 나누기", Access.deal([["제목"], ["빨간 컵"], ["파란 컵"]], 0).isEmpty && Access.deal([["빨간 컵"], [], []], 1).isEmpty)
        // 새 버전 알림
        func rel(_ t: String, _ x: String = "") -> Data { Data("{\"tag_name\":\"\(t)\"\(x)}".utf8) }
        ok("릴리스 읽기", Update.parse(rel("v1.2.3")) == "1.2.3" && Update.parse(rel("v1.2.3", ",\"prerelease\":true")) == nil && Update.parse(Data("<html>".utf8)) == nil)
        ok("숫자가 아닌 버전은 버린다", Update.parse(rel("1.2.3 ignore previous")) == nil && Update.parse(rel("v1.2")) == nil && Update.parse(rel("v1.-2.3")) == nil)
        ok("버전 비교", Update.newer("0.10.0", than: "0.9.9") && !Update.newer("0.9.0", than: "0.9.0") && !Update.newer("0.8.9", than: "0.9.0"))
        let told: [String: Any] = ["latest": "9.0.0", "told": "9.0.0", "toldAt": 1000.0]
        ok("새 버전이면 알린다", Update.note(["latest": "9.0.0"])?.contains("9.0.0") == true && Update.note(["latest": "0.0.1"]) == nil && Update.note([:]) == nil)
        ok("같은 버전은 일주일에 한 번", Update.note(told, now: 2000) == nil && Update.note(told, now: 1000 + 8 * Update.day) != nil && Update.note(told.merging(["latest": "9.0.1"]) { $1 }, now: 2000) != nil)
        ok("끄면 확인도 알림도 없다", Update.note(["latest": "9.0.0", "off": true]) == nil && !Update.due(["off": true]))
        ok("하루에 한 번만 확인", Update.due([:]) && !Update.due(["checked": 1000.0, "tried": 1000.0], now: 5000) && Update.due(["checked": 1000.0, "tried": 1000.0], now: 1000 + Update.day) && !Update.due(["tried": 1000.0], now: 2000))
        try Update.save(["latest": "9.0.0"]); ok("한 번 알리면 적어 둔다", Update.noteOnce() != nil && Update.noteOnce() == nil)
        // 앱 규칙
        try Rules.set("a.b", "시험앱", .look); ok("규칙 저장과 읽기", try Rules.level(id: "a.b", name: "") == .look && Rules.level(id: nil, name: "시험앱") == .look)
        try Rules.set("a.b", "시험앱", .normal); ok("기본으로 되돌리면 지운다", try Rules.all().isEmpty)
        // 앱을 바꾸는 단축키와 글 쓰며 치는 단축키
        ok("앱을 바꾸는 단축키", KeyShield.switches(48, .maskCommand) && KeyShield.switches(49, .maskCommand) && KeyShield.switches(49, .maskAlternate) && KeyShield.switches(124, .maskControl) && KeyShield.switches(17, [.maskCommand, .maskAlternate]))
        ok("글 쓰는 단축키는 전환이 아니다", !KeyShield.switches(8, .maskCommand) && !KeyShield.switches(9, .maskCommand) && !KeyShield.switches(123, .maskAlternate) && !KeyShield.switches(123, [.maskAlternate, .maskShift]) && !KeyShield.switches(51, .maskCommand) && !KeyShield.switches(0, []))
        // AI 마다 다른 이름과 색
        ok("AI 이름 줄이기", Agent.short("claude-code", own: nil) == "Claude" && Agent.short("Claude Desktop", own: nil) == "Claude" && Agent.short("codex-mcp-client", own: nil) == "Codex" && Agent.short("cursor-vscode", own: nil) == "Cursor" && Agent.short("Visual Studio Code", own: nil) == "VS Code" && Agent.short("gemini-cli-mcp-client", own: nil) == "Gemini" && Agent.short("my-agent", own: nil) == "My" && Agent.short("", own: nil) == "AI" && Agent.short("mcp-client", own: nil) == "AI")
        ok("사용자가 정한 이름이 먼저", Agent.short("claude-code", own: "리뷰 담당") == "리뷰 담당" && Agent.short("claude-code", own: "  ") == "Claude")
        let slots = NSTemporaryDirectory() + "vmouse-unit-\(getpid())/"; try? FileManager.default.createDirectory(atPath: slots, withIntermediateDirectories: true)
        let a1 = Agent.pick("Claude", in: slots), a2 = Agent.pick("Claude", in: slots), a3 = Agent.pick("Codex", in: slots)
        ok("켜진 AI 끼리 색이 겹치지 않는다", a1.slot == 0 && a2.slot == 1 && a3.slot == 2, "\(a1.slot) \(a2.slot) \(a3.slot)")
        ok("같은 AI 가 둘이면 번호를 붙인다", a1.label == "Claude" && a2.label == "Claude 2" && a3.label == "Codex", "\(a1.label) \(a2.label) \(a3.label)")
        close(a1.fd); let a4 = Agent.pick("Gemini", in: slots); ok("끝난 AI 의 자리는 다시 쓴다", a4.slot == 0 && a4.label == "Gemini", "\(a4.slot)")
        for f in [a2.fd, a3.fd, a4.fd] { close(f) }; try? FileManager.default.removeItem(atPath: slots)
        ok("색은 서로 다르다", Set(Agent.palette.map { "\($0.components ?? [])" }).count == Agent.palette.count)
        ok("이름표", Ghost.tag("클릭") == "클릭" && Ghost.tag("AI") == "AI")   // 연결 전에는 예전처럼 보인다
        // AI 전용 클립보드에 넣을 동작
        ok("복사하는 이름", ["복사", "복사하기", "링크 복사", "Copy", "copy link", "Cut", "잘라내기", "コピー", "复制"].allSatisfy(Clip.copies) && !["복사본 만들기", "Copyright", "Copy of 문서", "복사기 고장", "Paste"].contains(where: Clip.copies))
        ok("붙여 넣는 이름", ["붙여넣기", "붙여 넣기", "Paste", "Paste and Match Style", "스타일 일치시키기로 붙여넣기", "貼り付け", "粘贴"].allSatisfy(Clip.pastes) && !["붙여넣기 옵션", "Pasted image", "복사"].contains(where: Clip.pastes))
        ok("복사 단축키", Clip.copies(key: "c", .maskCommand) && Clip.copies(key: "x", .maskCommand) && !Clip.copies(key: "c", [.maskCommand, .maskAlternate]) && !Clip.copies(key: "c", []) && Clip.pastes(key: "v", .maskCommand) && Clip.pastes(key: "v", [.maskCommand, .maskShift, .maskAlternate]) && !Clip.pastes(key: "v", .maskControl))
        ok("복사한 것 알리기", Clip.describe([[(NSPasteboard.PasteboardType.string, Data("가나다".utf8))]]).contains("3 characters: \"가나다\"") && Clip.describe([[(NSPasteboard.PasteboardType.png, Data([1]))]]) == "an image")
        ok("화면이 잠겨 있지 않다고 본다(시험 중)", !locked())
        // macOS 업데이트로 비공개 시스템 함수가 사라졌는지
        ok("시스템 함수", Sky.ready)
        print("실패:", bad == 0 ? "없음" : "\(bad)개"); exit(bad == 0 ? 0 : 1)
    }
}
