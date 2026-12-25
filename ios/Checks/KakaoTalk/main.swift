import Foundation

// Checks for messages to the user's own KakaoTalk chat: the real app code (KakaoTalkPlanner.swift), run before every build.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

/// Every message fits, and nothing is lost or doubled
func checkWhole(_ text: String, _ what: String) {
    guard let pieces = KakaoTalkPlanner.pieces(of: text) else { return check(false, "\(what): too long") }
    check(pieces.allSatisfy { KakaoTalkPlanner.length($0) <= KakaoTalkPlanner.maxLetters }, "\(what): each message fits (\(pieces.map { KakaoTalkPlanner.length($0) }))")
    let bare = pieces.count == 1 ? pieces : pieces.map { String($0.dropFirst(6)) }
    let squeeze = { (s: String) in s.filter { !$0.isWhitespace && $0 != "." } }
    check(squeeze(bare.joined()) == squeeze(text), "\(what): nothing lost")
    check(!pieces.contains { $0.isEmpty }, "\(what): no empty message")
}

check(KakaoTalkPlanner.pieces(of: "대구 달서구 성서서로15길 26") == ["대구 달서구 성서서로15길 26"], "an address stays one message without a number")
check(KakaoTalkPlanner.pieces(of: " \n ") == [], "nothing to send")
check(KakaoTalkPlanner.pieces(of: "## 회의 요약\n\n**결정**: 다음 주 점검\r\n- 담당 확인") == ["회의 요약\n결정: 다음 주 점검\n- 담당 확인"], "no Markdown marks")

check(KakaoTalkPlanner.pieces(of: "카를로스 2세가 태어났어요.\n결정은 없어요. 할 일도 없어요.\n기준은 3.5.\n더 있어요...\n맞아요?")
      == ["카를로스 2세가 태어났어요\n결정은 없어요. 할 일도 없어요\n기준은 3.5.\n더 있어요...\n맞아요?"], "no dot alone at the end of a line")

let exact = String(repeating: "가", count: 200)
check(KakaoTalkPlanner.pieces(of: exact) == [exact], "exactly 200 characters are one message")
checkWhole(exact + "나", "201 characters without a gap")
checkWhole(String(repeating: "👷‍♀️", count: 90), "emojis are not torn apart")

let sentences = (1...14).map { "안건 \($0)은 화학물질 보관 장소의 표지를 새로 붙이고 담당자를 정하기로 했습니다." }
checkWhole(sentences.joined(separator: " "), "sentences")
checkWhole(sentences.joined(separator: "\n"), "lines")
let bySentence = KakaoTalkPlanner.pieces(of: sentences.joined(separator: " ")) ?? []
check(bySentence.count > 1 && bySentence.allSatisfy { $0.hasSuffix("했습니다") }, "messages end with a sentence")
check(bySentence.first?.hasPrefix("(1/\(bySentence.count)) ") == true, "messages are numbered")

check(KakaoTalkPlanner.pieces(of: String(repeating: "가", count: 1358)) != nil, "seven full messages are allowed")
check(KakaoTalkPlanner.pieces(of: String(repeating: "가", count: 1359)) == nil, "more is refused, never cut silently")
checkWhole(String(repeating: "가나다 라마바사 ", count: 88).trimmingCharacters(in: .whitespaces), "800 characters as told to Claude")
for length in [40, 97, 117, 118, 150, 193] {
    let line = String(repeating: "가", count: length - 1) + "."
    let text = String(Array(repeating: line, count: 800 / length).joined(separator: "\n").prefix(800))
    checkWhole(text, "800 characters in lines of \(length)")
}

for text in ["이거 카톡으로 보내 줘", "회의 요약 카톡으로 보내줘", "카카오톡으로 전송해 줘", "카톡에 남겨 줘", "다음 일정 주소 카톡으로 보내 줘"] {
    check(KakaoTalkPlanner.asksToSend(text), "KakaoTalk: \(text)")
}
for text in ["이거 뭐야?", "카톡 열어 줘", "카카오내비로 회사 안내해 줘", "카카오톡 화면 읽어 줘", "사진 보내 줘"] {
    check(!KakaoTalkPlanner.asksToSend(text), "not KakaoTalk: \(text)")
}

print(failures == 0 ? "All KakaoTalk checks passed" : "\(failures) KakaoTalk check(s) FAILED")
exit(failures == 0 ? 0 : 1)
