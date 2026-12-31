import Foundation

// Checks for the reading aide: the real app code (ReadingPlanner.swift).

var failures = 0
func check(_ ok: Bool, _ what: String) {
    if ok { print("  ok   \(what)") } else { failures += 1; print("  FAIL \(what)") }
}

print("Commands")
for text in ["독서시작", "독서 시작", "독서 시작해 줘.", "독서 모드 켜 줘", "이제 독서 시작할게요", "책 읽기 시작", "독서를 시작하자", "독서할래", "독서 시장", "start reading"] {
    check(ReadingPlanner.asksToStart(text), "starts: \(text)")
    check(!ReadingPlanner.asksToStop(text), "does not stop: \(text)")
}
for text in ["독서종료", "독서 끝", "독서 그만할래", "독서 모드 꺼 줘", "책 다 읽었어요", "책 읽기 끝낼게", "이제 독서 종료해 줘", "stop reading"] {
    check(ReadingPlanner.asksToStop(text), "stops: \(text)")
    check(!ReadingPlanner.asksToStart(text), "does not start: \(text)")
}
for text in ["독서 시작하는 방법 알려 줘", "독서가 뭐야", "독서실로 안내해 줘", "독서 모임 시작 시간이 언제야", "독서", "회의듣기 시작", "듣기시작", "독서 시작하지 마", "책 추천해 줘",
             "독서 그만두면 어떻게 돼", "그만", "종료", ""] {
    check(!ReadingPlanner.asksToStart(text) && !ReadingPlanner.asksToStop(text), "no command: \(text)")
}

print("Settings")
check(ReadingPlanner.offeredMinutes(nil) == 5 && ReadingPlanner.offeredMinutes(7) == 5 && ReadingPlanner.offeredMinutes(0) == 5 && ReadingPlanner.offeredMinutes(10) == 10, "interval")
check(ReadingPlanner.offeredPhotos(nil) == 2 && ReadingPlanner.offeredPhotos(50) == 2 && ReadingPlanner.offeredPhotos(1) == 1, "pictures")
check(ReadingLevel.standard == .middle, "middle school unless chosen otherwise")
check(ReadingPlanner.instructions(level: .middle).contains("middle school") && ReadingPlanner.instructions(level: .adult).contains("adult"), "the level is in the question")
check(ReadingPlanner.spokenLimit(minutes: 1) == 4 && ReadingPlanner.spokenLimit(minutes: 5) == 10, "less is spoken when the pictures come often")
check(ReadingPlanner.question(photos: 2, coarse: true, explained: ["참소"]).contains("Already explained: 참소"), "what was explained is sent along")

print("Answers")
let slander = ReadingNote(kind: .word, term: "참소", explanation: "남을 헐뜯어 죄가 있는 것처럼 일러바치는 것이에요.")
let borrowed = ReadingNote(kind: .sentence, term: "디도의 입을 빌려서", explanation: "시인이 디도의 대사로 자기 생각을 전했다는 뜻이에요.")
let good = "W|참소|남을 헐뜯어 죄가 있는 것처럼 일러바치는 것이에요.\nS|디도의 입을 빌려서…|시인이 디도의 대사로 자기 생각을 전했다는 뜻이에요."
check(ReadingPlanner.answer(good, explained: []) == .notes([slander, borrowed]), "word and sentence")
check(ReadingPlanner.answer("다음과 같아요.\n- **W | 참소 | 남을 헐뜯어 죄가 있는 것처럼 일러바치는 것이에요.**\n\nW|참소|또 나온 말이에요.", explained: []) == .notes([slander]), "Markdown, an introduction and a repetition")
check(ReadingPlanner.answer(good, explained: ["참소"]) == .notes([borrowed]), "not explained twice")
check(ReadingPlanner.answer(good, explained: ["참소", "디도의 입을 빌려서"]) == .nothingNew, "nothing left")
check(ReadingPlanner.answer("W|참소|남을 헐뜯어 죄가 있는 것처럼 일러바치는 것이에요.\nW|우유부단|어물어물 망설이기만 하", explained: []) == .notes([slander]), "cut off in the middle")
check(ReadingPlanner.answer("UNREADABLE", explained: []) == .unreadable && ReadingPlanner.answer("NONE.", explained: []) == .nothingNew, "nothing to explain")
for text in ["", "사진을 볼 수 없어요.", "W|참소", "W||뜻이에요.", "X|참소|뜻이에요."] { check(ReadingPlanner.answer(text, explained: []) == .broken, "not in the agreed form: \(text)") }
check(slander.spoken == "참소. 남을 헐뜯어 죄가 있는 것처럼 일러바치는 것이에요.", "as it is spoken")

check(ReadingPlanner.wasPartlyLegible(good + "\nPARTLY.") && !ReadingPlanner.wasPartlyLegible(good), "a large part could not be read")
check(ReadingPlanner.answer(good + "\nPARTLY", explained: []) == .notes([slander, borrowed]), "that line is no explanation")

print("Where the book is")
// Two pages of lines in the lower half, as on a picture of the glasses, and a few spines on a shelf above
let pages = (0..<20).flatMap { row in [CGRect(x: 0.38, y: 0.2 + Double(row) * 0.012, width: 0.14, height: 0.008), CGRect(x: 0.55, y: 0.2 + Double(row) * 0.012, width: 0.14, height: 0.008)] }
let shelf = (0..<8).map { CGRect(x: 0.05 + Double($0) * 0.05, y: 0.62, width: 0.03, height: 0.03) }
if let area = ReadingPlanner.bookArea(lines: shelf + pages) {
    check(pages.allSatisfy(area.contains), "both pages are kept")
    check(!shelf.contains(where: area.intersects), "the shelf is not")
    check(area.width < 0.45 && area.height < 0.4, "cut out closely")
} else { check(false, "book found") }
// Held at the lower right edge, one margin already outside the picture
let edge = pages.map { $0.offsetBy(dx: 0.3, dy: 0.4) }
if let area = ReadingPlanner.bookArea(lines: shelf.map { $0.offsetBy(dx: 0, dy: -0.3) } + edge) {
    // By its edges: Foundation's `contains` compares a rounded union and says no here on Linux
    let holdsAll = edge.allSatisfy { $0.minX >= area.minX && $0.maxX <= area.maxX && $0.minY >= area.minY && $0.maxY <= area.maxY }
    check(holdsAll && area.maxX <= 1.000001 && area.maxY <= 1 && area.minX > 0.5, "a book in the corner is found, too")
} else { check(false, "book in the corner found") }
check(ReadingPlanner.bookArea(lines: []) == nil && ReadingPlanner.bookArea(lines: shelf.prefix(3).map { $0 }) == nil, "no text found: the whole picture")
check(ReadingPlanner.bookArea(lines: (0..<10).map { CGRect(x: 0.02, y: 0.02 + Double($0) * 0.1, width: 0.95, height: 0.08) }) == nil, "the book fills the picture")
check(ReadingPlanner.bookArea(lines: (0..<8).map { CGRect(x: Double($0 % 2) * 0.6, y: Double($0 / 2) * 0.25, width: 0.05, height: 0.01) }) == nil, "scattered signs: the whole picture")
check(ReadingPlanner.enlargement(width: 640, height: 480) == 3 && ReadingPlanner.enlargement(width: 4000, height: 3000) == 0.5 && ReadingPlanner.enlargement(width: 0, height: 0) == 1, "enlarged with a limit, never beyond what is sent")

print("Rounds")
let start = Date(timeIntervalSince1970: 1_800_000_000)
func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }
var reading = ReadingSession(startedAt: start)
check(reading.isDue(at: start, minutes: 5), "the first pictures at once")
reading.beginRound(at: at(0))
check(!reading.isDue(at: at(100), minutes: 5), "running")
check(reading.finishRound(.explained([slander, borrowed]), at: at(60)) == nil, "goes on")
check(reading.words == 1 && reading.sentences == 1 && reading.explained == ["참소", "디도의 입을 빌려서"], "counted and remembered")
check(!reading.isDue(at: at(299), minutes: 5) && reading.isDue(at: at(300), minutes: 5), "every five minutes, from start to start")
check(reading.isDue(at: at(180), minutes: 3), "a changed interval counts at once")
check(!reading.isDue(at: at(70), minutes: 1) && reading.isDue(at: at(80), minutes: 1), "a breath after a long explanation")

print("Trouble")
reading.beginRound(at: at(300))
check(reading.finishRound(.noPhoto, at: at(310)) == nil, "no picture once")
check(!reading.isDue(at: at(350), minutes: 5) && reading.isDue(at: at(360), minutes: 5), "tried again after a minute")
reading.beginRound(at: at(360))
check(reading.finishRound(.noPhoto, at: at(370)) == nil, "twice")
reading.beginRound(at: at(420))
check(reading.finishRound(.noPhoto, at: at(430)) == .noPhoto, "three times: over")
var blurred = ReadingSession(startedAt: start)
for (index, outcome) in [ReadingSession.Outcome.unreadable, .unreadable, .nothingNew, .unreadable, .noAnswer, .unreadable, .unreadable].enumerated() {
    blurred.beginRound(at: at(Double(index) * 300))
    check(blurred.finishRound(outcome, at: at(Double(index) * 300 + 10)) == nil, "round \(index + 1): not three times the same in a row")
}
blurred.beginRound(at: at(2100))
check(blurred.finishRound(.unreadable, at: at(2110)) == .unreadable, "now it is")

print("Pause and end")
var paused = ReadingSession(startedAt: start)
paused.beginRound(at: at(0))
paused.pause(at: at(5))
paused.pause(at: at(200))
check(paused.isPaused && !paused.isDue(at: at(900), minutes: 5), "no pictures during a call or a route")
check(!paused.goesOn(at: at(7)) && paused.goesOn(at: at(8)), "in front again")
check(paused.ending(at: at(1800)) == nil && paused.ending(at: at(1805)) == .forgotten, "half an hour away: over, counted from the first pause")
paused.resume(at: at(900))
check(!paused.isDue(at: at(910), minutes: 5) && paused.isDue(at: at(920), minutes: 5), "goes on after a breath")
check(paused.ending(at: at(10_799)) == nil && paused.ending(at: at(10_800)) == .tooLong, "three hours at most")

print(failures == 0 ? "All reading checks passed" : "\(failures) reading checks FAILED")
exit(failures == 0 ? 0 : 1)
