import Foundation

// Checks for the latest photo handed to the Claude app: the real app code (PhotoHandoff.swift), run before every build.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

print("What goes to the shortcut")
for text in ["최근 찍은 사진 분석해 줘", "최근 사진 분석해줘.", "사진분석", "사진 분석해 줘", "마지막으로 찍은 사진 설명해 줘", "최근에 찍은 사진 뭐야?", "사진첩에서 최근 사진 봐 줘",
             "가장 최근 사진 클로드로 보내 줘", "최근 찍은 사진을 클로드에서 분석해 주세요", "Analyze my latest photo"] {
    check(PhotoHandoff.asksForLatest(text) && PhotoHandoff.isPlainRequest(text), "shortcut: \(text)")
}
for text in ["최근 사진에서 유통기한이 언제야?", "최근 찍은 사진에 있는 글씨 읽어 줘", "마지막 사진 몇 볼트라고 써 있어?"] {
    check(PhotoHandoff.asksForLatest(text) && !PhotoHandoff.isPlainRequest(text), "latest photo, answered here: \(text)")
}
for text in ["이거 뭐야?", "사진 찍어서 분석해 줘", "사진 찍어 줘", "방금 찍은 사진 더 자세히 설명해 줘", "최근 뉴스 알려 줘", "이 라벨 분석해 줘", ""] {
    check(!PhotoHandoff.asksForLatest(text) && !PhotoHandoff.isPlainRequest(text), "as before: \(text)")
}

print("There and back")
let start = Date(timeIntervalSince1970: 1_000)
let going = PhotoHandoff(question: "최근 사진 분석해 줘", startedAt: start, token: "T-1")
let link = going.shortcutURL(name: " 사진분석 ")
let items = link.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
func item(_ name: String) -> String? { items.first { $0.name == name }?.value }
check(link?.absoluteString.hasPrefix("shortcuts://x-callback-url/run-shortcut?name=%EC%82%AC") == true && item("name") == "사진분석", "the shortcut's name")
check(item("x-success") == "raybanclaude://photo-answer?token=T-1" && item("x-cancel") == item("x-success") && item("x-error") == "raybanclaude://photo-failed?token=T-1", "the ways back")
check(going.shortcutURL(name: "  ") == nil, "no name, no shortcut")

func back(_ text: String, after seconds: TimeInterval = 10) -> PhotoHandoff.Outcome? {
    URL(string: text).flatMap { going.outcome(of: $0, now: start.addingTimeInterval(seconds)) }
}
let answer = "소화기예요.\n**점검일**은 지났어요.".addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
check(back("raybanclaude://photo-answer?token=T-1&result=\(answer)") == .answer("소화기예요.\n점검일은 지났어요."), "text comes back: read aloud, without Markdown")
check(back("raybanclaude://photo-answer?token=T-1&result=") == .nothing && back("raybanclaude://photo-answer?token=T-1") == .nothing, "no text comes back")
check(back("raybanclaude://photo-answer?token=T-1&result=IMG_0412.HEIC") == .nothing, "only the photo comes back")
check(back("raybanclaude://photo-failed?token=T-1&errorMessage=x") == .error, "missing or broken shortcut")
check(back("raybanclaude://photo-answer?token=other&result=\(answer)") == nil && back("raybanclaude://photo-answer?result=\(answer)") == nil, "a foreign link is not read aloud")
check(back("raybanclaude://photo-answer?token=T-1&result=\(answer)", after: 600) == nil, "ten minutes later nobody waits")
check(back("raybanclaude://claude-talk-failed?token=T-1") == nil, "another link of this app")

print(failures == 0 ? "All photo handoff checks passed" : "\(failures) photo handoff check(s) FAILED")
exit(failures == 0 ? 0 : 1)
