import Foundation

// Checks for what is understood in a conversation outside the single functions: yes and no, seconds before a photo, sentences,
// and the app's own lists on the iPhone. The real app code, run before every build.

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

print("Yes and no")
for text in ["네", "네.", "예", "응", "응응", "네네", "그래", "그래 그렇게 해 줘", "좋아요", "음 네", "어 그래", "네 보내 줘", "보내 줘", "보내", "지금 시작해", "시작해 줘", "허용", "허용해 줘", "걸어 줘", "열어 줘", "해 줘",
             "부탁해", "맞아요", "한도 올려 줘", "계속해 줘", "사용해", "길 안내 시작해 줘", "오케이", "예스", "그러지 뭐", "할게요", "해 봐", "미안해 네 보내 줘", "yes", "OK", "ok please"] { check(YesNo.of(text) == true, "yes: \(text)") }
for text in ["아니", "아니요", "아뇨", "아니야 괜찮아", "보내지 마", "보내지 말아 줘", "안 보내", "안 갈래", "안 열어", "아닙니다", "괜찮아요", "나중에 할게", "다음에", "시작하지 마", "하지 마", "하지마", "안 돼", "안돼", "안 해", "싫어", "취소", "취소해 줘", "그만", "됐어", "필요 없어", "네 아니요 취소", "이따가", "이따가 할게", "조금 있다가 할게", "다음에 해 줘", "그냥 둬", "놔둬", "패스", "내가 할게", "안 가", "이제 됐어", "사용하지 말자",
             "no", "don't send it"] { check(YesNo.of(text) == false, "no: \(text)") }
for text in ["네이버 열어 봐", "예산이 얼마야", "예전에 갔던 데", "응급실 어디야", "그래프 설명해 줘", "회의 시작이 언제야", "내일 날씨 어때", "시작 시간 알려 줘", "네가 찾아 줘", "좋아하는 연주곡 틀어 줘", "준비됐어", "다 됐어", "그만큼 많아", "집으로 가자고 했던 사람 누구야", ""] {
    check(YesNo.of(text) == nil, "neither: \(text)")
}

print("The last answer once more")
for text in ["방금 답 읽어 줘", "다시 말해 줘", "한 번 더 말해 줘", "뭐라고?", "못 들었어"] { check(SayAgain.isAsked(text), "again: \(text)") }
for text in ["책 다시 읽어 줘", "방금 온 메일 읽어 줘", "다시 안내해 줘", "뭐라고 쓰여 있어"] { check(!SayAgain.isAsked(text), "not again: \(text)") }
for text in ["아니", "아니요 괜찮아요", "됐어"] { check(YesNo.isPlainNo(text), "no and nothing else: \(text)") }
for text in ["아니 대구", "안동", "그만큼 추워"] { check(!YesNo.isPlainNo(text), "more than a no: \(text)") }

print("Seconds before a photo")
for (text, seconds) in [("십오 초 뒤에 찍어 줘", 10), ("삼십 초 뒤에 찍어 줘", 10), ("오 초 뒤에 찍어 줘", 5), ("3초 뒤에 찍어 줘", 3), ("십 초 후에 찍어 줘", 10)] {
    check(CaptureTiming.delay(in: text) == seconds, "\(text) -> \(seconds)")
}
check(CaptureTiming.delay(in: "이거 뭐야") == nil, "no seconds named")

print("Sentences")
func cut(_ text: String) -> [String] { var rest = text; return SentenceSplitter.takeSentences(from: &rest) + [rest] }
check(cut("12. 25. 회의가 있어요. 다음 ") .first == "12. 25. 회의가 있어요.", "a date is not cut: \(cut("12. 25. 회의가 있어요. 다음 "))")
check(cut("비가 와요. 우산을 챙기세요. ").count >= 2, "two sentences")

print("The app's own lists")
struct Entry: Codable, Equatable { let id: Int; let text: String }
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lists-\(UUID().uuidString)")
try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let file = folder.appendingPathComponent("meetings.json")
func write(_ text: String) { try? Data(text.utf8).write(to: file) }
check(StoredList.read(Entry.self, at: file).isEmpty, "no file yet")
write("[{\"id\":1,\"text\":\"a\"},{\"id\":2,\"text\":\"b\"}]")
check(StoredList.read(Entry.self, at: file).count == 2 && !FileManager.default.fileExists(atPath: StoredList.aside(file).path), "a sound file, nothing put aside")
write("[{\"id\":1,\"text\":\"a\"},{\"id\":\"x\"},{\"id\":3,\"text\":\"c\"}]")
check(StoredList.read(Entry.self, at: file).map(\.id) == [1, 3], "one broken entry does not cost the others")
check((try? Data(contentsOf: StoredList.aside(file)))?.isEmpty == false, "the file as it was is kept")
write("[{\"id\":1,\"te")
check(StoredList.read(Entry.self, at: file).isEmpty && (try? String(contentsOf: StoredList.aside(file), encoding: .utf8)) == "[{\"id\":1,\"te", "half a file: kept aside, too")
try? FileManager.default.removeItem(at: folder)

print(failures == 0 ? "All checks of the conversation passed" : "\(failures) check(s) of the conversation FAILED")
exit(failures == 0 ? 0 : 1)
