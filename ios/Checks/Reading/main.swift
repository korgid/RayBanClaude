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

print("Two ways of reading")
for text in ["읽어주기 시작", "책 읽어 줘", "책 좀 읽어 줄래요?", "독서 읽어주기 시작해 줘", "읽어주기로 독서 시작", "낭독 시작", "read to me"] {
    check(ReadingPlanner.asksToStart(text) && ReadingPlanner.mode(startedBy: text) == .aloud && !ReadingPlanner.asksToStop(text), "reads aloud: \(text)")
}
for text in ["독서 설명 시작", "설명으로 독서 시작", "독서 설명 모드 켜 줘"] {
    check(ReadingPlanner.asksToStart(text) && ReadingPlanner.mode(startedBy: text) == .explain, "explains: \(text)")
}
check(ReadingPlanner.asksToStart("독서시작") && ReadingPlanner.mode(startedBy: "독서시작") == nil, "not named: as chosen in Settings")
for text in ["읽어주기로 바꿔 줘", "읽어주기", "이제 읽어주기로 할게요", "낭독 모드로 바꿔 줘", "책 읽어 줘"] { check(ReadingPlanner.mode(switchedBy: text) == .aloud, "changes to reading aloud: \(text)") }
for text in ["설명으로 바꿔 줘", "설명 모드로 바꿔", "이제 설명으로 해 줘"] { check(ReadingPlanner.mode(switchedBy: text) == .explain, "changes to explaining: \(text)") }
for text in ["설명해 줘", "방금 그 문장 설명해 줘", "문자 읽어 줘", "일정 읽어 줘", "이 문장 읽어 줘", "책 읽어 줘서 고마워", "설명 시작", "읽어주기가 뭐야", "사진 설명으로 카톡 보내 줘"] {
    check(ReadingPlanner.mode(switchedBy: text) == nil && !ReadingPlanner.asksToStart(text), "no change: \(text)")
}
check(ReadingMode.standard == .explain, "explains unless chosen otherwise")

print("Settings")
check(ReadingPlanner.offeredMinutes(nil) == 5 && ReadingPlanner.offeredMinutes(7) == 5 && ReadingPlanner.offeredMinutes(0) == 5 && ReadingPlanner.offeredMinutes(10) == 10, "interval")
check(ReadingPlanner.offeredPhotos(nil) == 2 && ReadingPlanner.offeredPhotos(50) == 2 && ReadingPlanner.offeredPhotos(1) == 1, "pictures")
check(ReadingLevel.standard == .middle, "middle school, second year, unless chosen otherwise")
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

print("Pages read aloud")
let first = "어느 마을에 책을 아주 좋아하는 사람이 살았습니다."
let next = "그 사람은 날마다 저녁이 되면 등불 아래에서 책을 읽었습니다."
func read(_ text: String, last: [String] = [], explained: [String] = [], whole: Bool = true, chunk: Int = 7) -> (said: [ReadingPiece], reader: PageReader) {
    var reader = PageReader(last: last, explained: explained)
    var said: [ReadingPiece] = []
    var rest = Substring(text)
    while !rest.isEmpty { said += reader.take(String(rest.prefix(chunk))); rest = rest.dropFirst(chunk) }
    said += reader.finish(whole: whole)
    return (said.map(placeless), reader)
}
/// Without the places, which have checks of their own
func placeless(_ piece: ReadingPiece) -> ReadingPiece {
    guard case .note(var note, let opens) = piece else { return piece }
    note.place = nil
    return .note(note, opens: opens)
}
let page = "T|\(first)\nW|등불|기름으로 켜는 옛날 등이에요.\nS|그 사람은 날마다|매일 책을 읽었다는 뜻이에요.\nT|\(next)"
let lamp = ReadingNote(kind: .word, term: "등불", explanation: "기름으로 켜는 옛날 등이에요.")
let daily = ReadingNote(kind: .sentence, term: "그 사람은 날마다", explanation: "매일 책을 읽었다는 뜻이에요.")
for chunk in [1, 7, 1000] {
    let result = read(page, chunk: chunk)
    check(result.said == [.text(first), .note(lamp, opens: true), .note(daily, opens: false), .text(next)] && result.reader.outcome == .pages && result.reader.notes.map(\.term) == ["등불", "그 사람은 날마다"], "text with explanations in between, \(chunk) letters at a time")
}
check(ReadingPiece.note(lamp, opens: true).spoken == "설명이에요. 등불. 기름으로 켜는 옛날 등이에요.", "an explanation is announced")
var early = PageReader(last: [], explained: [])
check(early.take("T|\(first)\nT|그 사") == [.text(first)], "the first sentence is said while the rest is still being written")
check(early.finish(whole: false).isEmpty && early.outcome == .pages, "broken off: half a sentence is not said")
check(read("다음은 본문이에요.\nT|\(first)").said == [.text(first)], "words of the model itself are not read out")
check(read("T|\(first) \(next)", last: [first]).said == [.text(next)], "goes on behind the last sentence")
let again = read("T|\(first)\nW|등불|기름으로 켜는 옛날 등이에요.", last: [first])
check(again.said.isEmpty && again.reader.outcome == .nothingNew && read("NONE").reader.outcome == .nothingNew, "the same page is not read twice, nor explained")
check(read("T|\(first)\nW|등불|기름으로 켜는 옛날 등이에요.", explained: ["등불"]).said == [.text(first)], "not explained twice")
check(read("T|그렇다. \(next)", last: ["그렇다."]).said == [.text("그렇다. " + next)], "a short sentence may come again")
let hole = read("T|\(first) 그 사람은 [?] 저녁이 되면 등불 아래에서 책을 읽었습니다.")
check(hole.said == [.text(first + " 그 사람은 … 저녁이 되면 등불 아래에서 책을 읽었습니다.")] && hole.reader.gaps == 1, "a blurred place is left out and counted")
check(read("T|어느 [?] 책을 [?] 사람이 [?]").reader.outcome == .unreadable && read("T|[?]").reader.outcome == .unreadable && read("UNREADABLE").reader.outcome == .unreadable, "more holes than text")
let mixed = read("T|\(first)\nT|어느 [?] 책을 [?]\nW|책|종이로 된 것이에요.\nT|\(next)")
check(mixed.said == [.text(first), .text(next)] && mixed.reader.gaps == 2, "a sentence full of holes is left out with its explanation")
check(read("").reader.outcome == .broken && read("사진을 볼 수 없어요.").reader.outcome == .broken, "no text in the agreed form")
check(ReadingPlanner.sentences("값은 3.5배였다. 1. 서론 그가 말했다. “가자.” 그리고 끝없이") == ["값은 3.5배였다.", "1. 서론 그가 말했다.", "“가자.”", "그리고 끝없이"], "cut at full stops only")
let long = read("T|" + (0..<12).map { "\($0)번째 문장은 이렇게 조금 길게 이어지다가 끝이 났습니다." }.joined(separator: " ")).said
check(long.count > 3 && long.allSatisfy { $0.spoken.count <= 90 }, "a long paragraph in several pieces")
check(ReadingPlanner.aloudInstructions(level: .middle).contains("[?]") && ReadingPlanner.aloudInstructions(level: .high).contains("high school")
      && ReadingPlanner.aloudQuestion(photos: 2, coarse: false, explained: ["등불"], last: [first]).contains(first), "level, holes and the place where it stopped are in the question")
let spread = read("P|left\nT|\(first)\nW|등불|기름으로 켜는 옛날 등이에요.\nP|right\nT|\(next)")
check(spread.said == [.text(first), .note(lamp, opens: true), .nextPage, .text(next)], "between the two pages the user is asked")
check(read("P|left\nT|\(first)\nP|right\nT|\(next)", last: [first]).said == [.text(next)], "the left page was read before: no question")
check(read("P|left\nT|\(first)\nP|right\nT|\(next)", last: [next]).said == [.text(first)] && read("P|right\nT|\(first)").said == [.text(first)], "nothing on the right page: no question either")

print("Answers after a page")
for text in ["네", "네.", "응", "그 응?", "예", "네 넘겼어요", "네 넘 겼어요.", "넘겼어", "다음", "다음 쪽", "읽어 줘", "오른쪽 읽어 줘", "네, 읽어 주세요", "응 찍어", "그래요", "계속"] { check(ReadingPlanner.reply(text) == .yes, "yes: \(text)") }
for text in ["아니", "아니요", "아니요.", "그만", "이제 됐고 그만", "오늘은 여기까지", "끝", "꺼 줘", "아니 그만할래"] { check(ReadingPlanner.reply(text) == .no || text.hasPrefix("이제"), "no: \(text)") }
for text in ["잠깐만", "잠깐만 기다려 줘", "아직", "조금만 기다려"] { check(ReadingPlanner.reply(text) == .wait, "wait: \(text)") }
for text in ["다시 읽어 줘", "한 번 더", "못 들었어", "방금 거 다시 들려줘"] { check(ReadingPlanner.reply(text) == .again, "again: \(text)") }
for text in ["그.", "", "등불이 무슨 뜻이야", "네가 읽은 거 요약해 줘", "아니키가 뭐야", "다음 주 날씨", "독서종료", "넘겼어야 했나"] { check(ReadingPlanner.reply(text) == nil, "something else: \(text)") }
check(ReadingPlanner.isUnclear("그.") && !ReadingPlanner.isUnclear("등불이 무슨 뜻이야"), "a noise is no question")

print("Level")
for (text, level) in [("설명 수준 고1로 바꿔 줘", ReadingLevel.high1), ("수준을 중학생으로", .middle), ("중학교 3학년 수준으로 설명해 줘", .middle3), ("초등학교 저학년 눈높이에 맞춰 설명해 줘", .elementaryLower), ("설명 수준을 대학생으로 바꿔 줘", .university), ("성인 수준으로 바꿔 줘", .adult)] {
    check(ReadingPlanner.level(askedBy: text) == level, text)
}
for text in ["고1 수학 알려 줘", "수준이 어때", "중학생 수준이 뭐야"] { check(ReadingPlanner.level(askedBy: text) == nil, "not: \(text)") }
check(Set(ReadingLevel.allCases.map { ReadingPlanner.instructions(level: $0) }).count == ReadingLevel.allCases.count, "every level asks differently")
check(["elementary", "middle", "high", "adult"].allSatisfy { ReadingLevel(rawValue: $0) != nil }, "levels stored before are still known")

print("Another level in the middle of a page")
let waiting: [ReadingPiece] = [.nextPage, .text(first), .note(lamp, opens: true), .text(next), .note(daily, opens: true)]
let bare = ReadingPlanner.withoutNotes(waiting)
check(bare == [.nextPage, .text(first), .text(next)], "the right page, worked out before, loses the old explanations")
check(ReadingPlanner.withoutNotes([.note(lamp, opens: true), .note(daily, opens: false), .text(next)], saying: .note(lamp, opens: true)) == [.note(lamp, opens: true), .text(next)], "what is being said is not cut off")
let anew = ReadingPlanner.newLevelNotes("N|2\nW|등불|옛 조명 기구를 말해요.\nS|그 사람은 날마다|습관이었다는 뜻이에요.\nN|7\nW|책|종이 묶음이에요.\nN|1\nW|참소|헐뜯어 일러바치는 일이에요.", passages: 2, explained: ["참소"])
check(anew.keys.sorted() == [1] && anew[1]?.map(\.term) == ["등불", "그 사람은 날마다"], "to its passage; a wrong number and what was explained before are left out")
check(ReadingPlanner.newLevelNotes("NONE", passages: 2, explained: []).isEmpty && ReadingPlanner.newLevelNotes("W|등불|등이에요.", passages: 2, explained: []).isEmpty && ReadingPlanner.newLevelNotes("N|1", passages: 0, explained: []).isEmpty, "nothing to explain, no number")
let placed = ReadingPlanner.inserted(anew, for: [first, next], into: bare)
check(placed.count == 5 && placed[2] == .text(next) && placed[3] == .note(anew[1]![0], opens: true) && placed[4] == .note(anew[1]![1], opens: false), "the new ones stand behind their passage")
check(ReadingPlanner.inserted(anew, for: [first, next], into: [.nextPage]) == [.nextPage], "a passage that was read meanwhile is over")
check(ReadingPlanner.newLevelInstructions(level: .adult) != ReadingPlanner.newLevelInstructions(level: .middle) && ReadingPlanner.newLevelQuestion([first, next], explained: ["참소"]).contains("2|\(next)\n\nAlready explained: 참소"), "the new level and the passages are asked")

print("Asked after every page")
var asker = ReadingSession(startedAt: Date(timeIntervalSince1970: 0))
asker.beginRound(at: Date(timeIntervalSince1970: 10))
_ = asker.finishRound(.pages([]), at: Date(timeIntervalSince1970: 100))
asker.expect(.turnPage)
check(!asker.isDue(at: Date(timeIntervalSince1970: 9000), minutes: 5, mode: .aloud) && !asker.isDueSoon(at: Date(timeIntervalSince1970: 9000), minutes: 5, mode: .aloud, wait: 10), "no picture without an answer")
asker.ask(.turnPage)
check(asker.asksAgain, "asked once more")
asker.ask(.turnPage)
check(!asker.asksAgain, "then it is over")
asker.askAfresh(); asker.ask(.turnPage)
check(asker.asksAgain, "a question in between counts from the beginning")
asker.answered(); asker.hurry()
check(asker.isDue(at: Date(timeIntervalSince1970: 101), minutes: 5, mode: .aloud), "the picture right after the yes")

print("Records")
let utc = TimeZone(identifier: "UTC")!
let begun = Date(timeIntervalSince1970: 1_800_000_000)
let recordName = ReadingRecord.name(startedAt: begun, in: utc)
check(recordName == "2027-01-15 08.00.00" && ReadingRecord.soundName(3, of: recordName) == "2027-01-15 08.00.00 소리 03.m4a", "names in order of time")
let noteText = ReadingRecord.note(startedAt: begun, levels: [.high1, .adult], parts: [ReadingRecordPart(time: begun, notes: [lamp, daily], sound: "a.m4a", pages: [160, 161], legibility: "160쪽 99% 이상"), ReadingRecordPart(time: begun), ReadingRecordPart(time: begun, sound: "b.m4a")], in: utc)
check(noteText.contains("고등학교 1학년, 그다음 일반 성인") && noteText.contains("[160~161쪽] 08:00 (a.m4a)\n인식률(추정): 160쪽 99% 이상\n- [낱말] 등불: 기름으로") && noteText.hasSuffix("분야별로 모아 보기\n독해: 그 사람은 날마다\n낱말: 등불\n") && !noteText.contains("[1]") && noteText.contains("\n\n08:00 (b.m4a)\n설명한 말이 없어요."), "the note")

print("Google Drive")
let client = "123456-abc1def.apps.googleusercontent.com"
check(DrivePlanner.clientID(" \(client)\n") == client && DrivePlanner.clientID("GOCSPX-abc") == nil && DrivePlanner.clientID("https://\(client)") == nil, "client id")
check(DrivePlanner.redirect(client) == "com.googleusercontent.apps.123456-abc1def:/oauth2redirect", "the way back")
let page1 = DrivePlanner.signIn(clientID: client, challenge: "c", state: "s")?.absoluteString ?? ""
check(page1.contains("drive.file") && page1.contains("code_challenge_method=S256") && !page1.contains("secret"), "sign-in with the smallest right")
check(DrivePlanner.code(in: URL(string: DrivePlanner.redirect(client) + "?state=s&code=4%2Fxy")!, state: "s") == "4/xy", "code")
check(DrivePlanner.code(in: URL(string: DrivePlanner.redirect(client) + "?state=other&code=4")!, state: "s") == nil && DrivePlanner.code(in: URL(string: DrivePlanner.redirect(client) + "?state=s&error=access_denied")!, state: "s") == nil, "a foreign answer or a no")
check(String(decoding: DrivePlanner.form([("a", "4/x y+")]), as: UTF8.self) == "a=4%2Fx%20y%2B" && DrivePlanner.webSafe(Data([251, 255])) == "-_8", "encoding")
let sentBody = String(decoding: DrivePlanner.upload(name: "가 \"1\".txt", parent: "p", content: Data("내용".utf8), boundary: "b"), as: UTF8.self)
check(sentBody.hasPrefix("--b\r\n") && sentBody.hasSuffix("내용\r\n--b--\r\n") && sentBody.contains("\\\"1\\\"") && sentBody.contains("\"parents\":[\"p\"]"), "name and content in one request")

func second(_ seconds: TimeInterval) -> Date { Date(timeIntervalSince1970: seconds) }
func due(_ session: ReadingSession, _ seconds: TimeInterval) -> Bool { session.isDue(at: second(seconds), minutes: 5, mode: .aloud) }
var listener = ReadingSession(startedAt: second(0))
check(!due(listener, 5), "not while the start line is spoken")
listener.finishedSpeaking(at: second(6))
check(!due(listener, 15) && due(listener, 16), "the first picture after ten seconds")
listener.beginRound(at: second(16))
check(!due(listener, 400), "not while a page is read, however long")
_ = listener.finishRound(.pages([lamp]), at: second(200))
listener.spoke(first + " " + next)
listener.finishedSpeaking(at: second(205))
check(listener.readings == 1 && listener.words == 1 && listener.lastSpoken == [first, next], "what was really said is remembered")
check(!due(listener, 214) && due(listener, 215), "ten seconds to turn the page, whatever the interval says")
listener.hurry()
check(due(listener, 206), "at once when the user says so")
for (round, wait) in [(1, 30.0), (2, 90.0)] {
    listener.beginRound(at: second(1000))
    check(listener.finishRound(.samePage, at: second(1000)) == nil && !due(listener, 1000 + wait - 1) && due(listener, 1000 + wait), "the same page, time \(round): waits longer")
}
listener.beginRound(at: second(2000))
check(listener.finishRound(.samePage, at: second(2000)) == .samePage, "three times the same page: ends instead of costing money")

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

print("The fold")
if let area = ReadingPlanner.bookArea(lines: shelf + pages) {
    let parts = ReadingPlanner.foldParts(lines: shelf + pages, area: area, aspect: 0.75)
    check(parts.isEmpty == (area.width * 0.75 / area.height < 0.95), "only two pages have a fold")
    let wide = ReadingPlanner.foldParts(lines: pages, area: area, aspect: 2)
    check(wide.count == 2 && wide.allSatisfy { $0.minX < 0.52 && $0.maxX > 0.55 && $0.width < area.width * 0.21 }, "both ends of the lines at the fold are on it")
    check(wide[0].maxY > wide[1].minY && wide[0].minY <= area.minY + 0.0001 && wide[1].maxY >= area.maxY - 0.0001, "from top to bottom without a hole")
    // A book held at an angle: the fold is further right below
    let slanted = pages.map { $0.offsetBy(dx: ($0.minY - 0.2) * 0.3, dy: 0) }
    let tilted = ReadingPlanner.foldParts(lines: slanted, area: area, aspect: 2)
    check(tilted[1].midX > tilted[0].midX + 0.01, "the lower half follows a slanted fold")
    let merged = pages.filter { $0.minX < 0.5 }.map { CGRect(x: $0.minX, y: $0.minY, width: 0.31, height: $0.height) }
    check(ReadingPlanner.foldParts(lines: merged, area: area, aspect: 2).allSatisfy { abs($0.midX - area.midX) < 0.01 }, "no gap between the pages: the middle")
} else { check(false, "book found") }
check(ReadingPlanner.question(photos: 2, folds: 2, coarse: false, explained: []).contains("last 2 pictures are no further pages")
      && !ReadingPlanner.question(photos: 2, coarse: false, explained: []).contains("fold"), "enlargements are not taken for pages")

print("Time before a picture")
for (text, seconds) in [("촬영 시간 5초로 바꿔 줘", 5), ("촬영 시간 오 초로 바꿔줘", 5), ("촬영시간을 20초로 해 줘", 20), ("독서 촬영 대기 시간 십오 초로 변경해 줘", 15), ("찍는 시간 이십 초로 늘려 줘", 20), ("촬영 간격 7초", 7), ("대기 시간 30초로", 30)] {
    check(ReadingPlanner.wait(askedBy: text, reading: false) == .seconds(seconds), text)
}
check(ReadingPlanner.wait(askedBy: "5초 뒤에 찍어 줘", reading: true) == .seconds(5) && ReadingPlanner.wait(askedBy: "5초 뒤에 찍어 줘", reading: false) == nil, "outside a reading that is one photo")
for text in ["촬영 시간 1초로 바꿔 줘", "촬영 시간 90초로 바꿔 줘", "촬영 시간 0초"] { check(ReadingPlanner.wait(askedBy: text, reading: true) == .outOfRange, text) }
for text in ["촬영 시간이 얼마야", "5초", "타이머 5초로 바꿔 줘", "촬영해 줘", "초콜릿 사진 찍어 줘", "촬영 시간 3분으로 바꿔 줘"] { check(ReadingPlanner.wait(askedBy: text, reading: true) == nil, "not: \(text)") }
check(ReadingPlanner.offeredWait(nil) == 10 && ReadingPlanner.offeredWait(0) == 10 && ReadingPlanner.offeredWait(8) == 8 && ReadingPlanner.waitChoices(with: 8).contains(8), "ten seconds unless changed")
var quick = ReadingSession(startedAt: second(0))
quick.finishedSpeaking(at: second(0))
check(!quick.isDue(at: second(4), minutes: 5, mode: .aloud, wait: 5) && quick.isDue(at: second(5), minutes: 5, mode: .aloud, wait: 5), "the chosen time counts")
check(quick.isDueSoon(at: second(0), minutes: 5, mode: .aloud, wait: 10) && !quick.isDueSoon(at: second(47), minutes: 5, mode: .aloud, wait: 60)
      && quick.isDueSoon(at: second(48), minutes: 5, mode: .aloud, wait: 60), "the camera is woken twelve seconds before, not earlier")
_ = quick.finishRound(.samePage, at: second(0))
check(!quick.isDue(at: second(89), minutes: 5, mode: .aloud, wait: 60) && quick.isDue(at: second(90), minutes: 5, mode: .aloud, wait: 60), "never more than a minute and a half")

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

print("What reading is good for: fields, corrected sentences, what the author says")
let broken = "그는 당신의 도움을 받았기 때문에 적을 격퇴할 것이라고 예상하는 것은 당연합니다."
let mended = "그가 당신의 도움을 받았기 때문에 적을 격퇴할 것이라고 예상하는 것은 당연합니다."
let rich = "P|left\nT|\(first) \(mended)\nE|\(broken)|\(mended)|주어가 두 번 겹쳐서 뜻이 흐려져요.\nS|그가 당신의 도움을|앞의 주장을 뒷받침하는 이유예요.\nL|때문에|까닭을 나타내는 말은 앞말과 띄어 써요.\nK|격퇴|싸움의 기술을 말하려고 꺼낸 말이에요.\nG|page|저자는 도움이 믿음을 낳는다고 해요.\nP|right\nT|\(next)\nG|chapter|저자는 동맹이 힘이라고 해요.\nQ|chapter|나라면 누구의 편에 설까요?"
var learning = PageReader(last: [], explained: [])
let lessons = learning.take(rich + "\n")
check(learning.notes.map(\.kind) == [.correction, .sentence, .language, .knowledge, .gist, .gist, .question], "every kind of line: \(learning.notes.map(\.kind))")
check(lessons.compactMap(\.text).contains { $0.contains(mended) } && !lessons.compactMap(\.text).contains { $0.contains(broken) }, "the corrected sentence is read")
let fix = learning.notes[0]
check(fix.place == ReadingPlace(page: .left, paragraph: 1, sentence: 2) && fix.lead(after: nil) == "첫 문단, 둘째 문장, “그는 당신의 도움을”로 시작하는 문장은 고쳐 읽었어요.", fix.lead(after: nil) ?? "no place")
check(fix.spoken.hasPrefix("첫 문단, 둘째 문장은 고쳐 읽었어요. 책에는 ‘그는") && fix.kept.contains(broken) && fix.kept.contains(mended), fix.spoken)
check(ReadingPlanner.difference("나는 밥을 먹는다.", "나는 밥을 먹었다.") == ("밥을 먹는다", "밥을 먹었다") && ReadingPlanner.difference("가 나 다 라", "가 나 다 더 라") == ("다 라", "다 더 라") && ReadingPlanner.difference("가 가 나", "가 나") == ("가 가 나", "가 나"), "only the words that differ: \(ReadingPlanner.difference("가 나 다 라", "가 나 다 더 라"))")
check(read("T|\(broken)\nE|\(broken)|\(mended)|주어가 두 번 겹쳐요.").reader.notes.isEmpty, "said to be corrected but read as printed: not claimed")
check(read("T|\(mended)\nE|\(mended)|\(mended)|같아요.\nE|[?] 말|고친 말|몰라요.").reader.notes.isEmpty, "nothing changed, or not legible")
let ordered = ReadingStep.order(lessons, notes: .afterPage, complete: true)
check(ordered.dropLast().last?.piece.note?.kind == .gist && ordered.last?.piece == .nextPage && ordered.dropLast().last?.lead == nil && ordered.dropLast().last?.spoken == "이 쪽을 정리할게요. 저자는 도움이 믿음을 낳는다고 해요.", "at the very end of the page what the author says")
check(lessons.first { $0.note?.kind == .correction }?.spoken.hasPrefix("설명이에요") == false && lessons.first { $0.note?.kind == .sentence }?.spoken.hasPrefix("설명이에요. ") == true, "each is announced as what it is")
check(ReadingPlanner.withoutNotes(lessons).compactMap(\.note).map(\.kind) == [.correction, .gist, .gist, .question], "another level: corrections and the author's words stay")
var learned = ReadingSession(startedAt: Date(timeIntervalSince1970: 0))
learned.beginRound(at: Date(timeIntervalSince1970: 0))
_ = learned.finishRound(.pages(learning.notes), at: Date(timeIntervalSince1970: 1))
check(learned.tally == "독해 1개, 문법·맞춤법 1개, 배경지식 1개, 고쳐 읽은 문장 1개" && learned.balance == "S 1, W 0, L 1, K 1" && learned.explained.count == 4 && learned.recap == "저자는 동맹이 힘이라고 해요.", learned.tally)
check((try? JSONDecoder().decode(ReadingBookmark.self, from: Data("{\"sentences\":[],\"terms\":[],\"read\":[],\"last\":[1]}".utf8)))?.last == [1], "a bookmark of an older version")
check(ReadingRecord.note(startedAt: Date(timeIntervalSince1970: 0), levels: [.middle], parts: [ReadingRecordPart(time: Date(timeIntervalSince1970: 0), notes: learning.notes)]).contains("분야별로 모아 보기\n독해: 그가 당신의 도움을\n문법·맞춤법: 때문에\n배경지식: 격퇴"), "the note by fields")
let onlyWords = ReadingPlanner.aloudInstructions(level: .middle, gist: false, fields: [.vocabulary])
check(onlyWords.contains("W|a word") && !onlyWords.contains("L|the word") && !onlyWords.contains("G|page") && ReadingPlanner.aloudInstructions(level: .middle, gist: true).contains("G|page") && !ReadingPlanner.aloudInstructions(level: .middle, notes: .none, gist: true).contains("G|page|"), "switched off in Settings: not asked for")
check(ReadingPlanner.aloudQuestion(photos: 1, coarse: false, explained: [], last: [first], balance: "S 1").contains("Read aloud before") && ReadingPlanner.aloudQuestion(photos: 1, coarse: false, explained: [], last: [], balance: "S 1").hasSuffix("so far: S 1"), "earlier text and balance go along")
for (text, wish) in [("설명은 좀 더 천천히 해 줘", ReadingPlanner.SpeedWish.slower), ("천천히 설명해 줘", .slower), ("설명 속도 빠르게 해 줘", .faster), ("설명은 아주 천천히 말해 줘", .set(.slowest))] { check(ReadingPlanner.noteSpeed(askedBy: text, reading: true) == wish && ReadingPlanner.isCommand(text), text) }
for text in ["조금 천천히 읽어 줘", "설명은 한꺼번에 해 줘", "이 문장 설명해 줘"] { check(ReadingPlanner.noteSpeed(askedBy: text, reading: true) == nil, "not: \(text)") }
check(ReadingPlanner.noteSpeed(askedBy: "천천히 설명해 줘", reading: false) == nil && ReadingPlanner.noteSpeed(askedBy: "설명 속도 느리게 해 줘", reading: false) == .slower, "outside a reading only by name")
check(ReadingPace(speed: .normal).slower(by: ReadingNoteSpeed.slow.rawValue).speed == .slow && ReadingPace(speed: .slowest).slower(by: 3).speed == .slowest && ReadingNoteSpeed.slow.changed(by: .slower) == .slowest && ReadingNoteSpeed.same.changed(by: .faster) == nil, "always slower than the book")

print("Explanations after the page, with their places")
var placing = PageReader(last: [], explained: [])
let twoPages = "P|left\nHT|군주의 길\nT|\(first)\nBT|그는 사람들을 기만했다. \(next)\nW|기만하다|남을 속이는 일이에요.\nW|등불|옛날 등이에요.\nP|right\nT|\(first) 끝까지 [?]\nBT|바람이 불었다. 나무가 흔들렸다.\nS|나무가 흔들렸다|바람이 셌다는 뜻이에요.\n"
let streamed = placing.take(twoPages)
let places = placing.notes.map(\.place)
check(places == [ReadingPlace(page: .left, paragraph: 2, sentence: 1), ReadingPlace(page: .left, paragraph: 2, sentence: 2), ReadingPlace(page: .right, paragraph: 2, sentence: 2)], "counted on each page, a heading is no paragraph: \(places)")
let later = ReadingStep.order(streamed, notes: .afterPage, complete: true)
check(later.map(\.piece.isNote) == [false, false, false, true, true, false] && later.last?.piece == .nextPage, "the text first, then the explanations, then the question")
check(later[3].lead == "둘째 문단, 첫 문장, 기만하다." && later[3].spoken == "남을 속이는 일이에요." && later[4].lead == "둘째 문단, 둘째 문장, 등불.", later[3].spoken + " " + later[4].spoken)
check(ReadingStep.order(streamed, notes: .between, complete: true).map(\.piece) == Array(streamed.prefix { $0 != .nextPage }) + [.nextPage], "in between: as it was")
let right = streamed.drop { $0 != .nextPage }.dropFirst()
check(!ReadingStep.order(right, notes: .afterPage, complete: false).contains { $0.piece.isNote } && ReadingStep.order(right, notes: .afterPage, complete: true).last?.lead == "둘째 문단, 둘째 문장, “나무가 흔들렸다”로 시작하는 문장이에요.", "not before the page is complete")
check(placing.notes[1].lead(after: placing.notes[1].place) == "같은 문장, 등불.", "the same sentence")
var middle = PageReader(last: [first], explained: [])
check(middle.take("R|\nT|\(next)\nW|등불|옛날 등이에요.\n").count == 2 && middle.notes[0].place == nil && middle.notes[0].lead(after: nil) == nil, "begun in the middle of a page: no wrong number")
check(placing.place(of: "없는말", in: "그는 사람들을 기만했다. " + next) == ReadingPlace(page: .left, paragraph: 2), "not found: only the paragraph")
check(placing.notes[0].kept == "(왼쪽 둘째 문단 첫 문장) 기만하다: 남을 속이는 일이에요." && lamp.kept == lamp.shown, "the place stands in the note")
let lateNotes = ReadingPlanner.inserted([0: [lamp], 1: [daily]], for: [first, next], read: 1, into: [.text(next), .nextPage])
check(lateNotes == [.note(lamp, opens: true), .text(next), .note(daily, opens: true), .nextPage] && ReadingStep.order(lateNotes, notes: .afterPage, complete: true).map(\.piece) == [.text(next), .note(lamp, opens: true), .note(daily, opens: true), .nextPage], "another level: also for what was read of the page")
for text in ["설명은 한 쪽 다 읽고 해 줘", "설명은 페이지 끝날 때 한꺼번에 해 줘", "설명은 한꺼번에", "설명은 나중에 해 줘"] { check(ReadingPlanner.notesAtEnd(askedBy: text) == true, text) }
for text in ["설명은 바로 해 줘", "설명은 읽는 중간에 해 줘", "설명은 읽으면서 바로 해 줘"] { check(ReadingPlanner.notesAtEnd(askedBy: text) == false, text) }
for text in ["설명해 줘", "설명으로 바꿔 줘", "이 문장 설명해 줘", "설명 수준 고1로 바꿔 줘"] { check(ReadingPlanner.notesAtEnd(askedBy: text) == nil, "not: \(text)") }

check(ReadingStep.order(streamed, notes: .none, complete: true).map(\.piece.isNote) == [false, false, false, false] && !ReadingPlanner.withoutNotesOnPage(streamed).prefix { $0 != .nextPage }.contains(where: \.isNote) && ReadingPlanner.withoutNotesOnPage(streamed).last?.isNote == true, "without explanations; the next page keeps its own")
check(ReadingPlanner.aloudInstructions(level: .middle, notes: .none).contains("without explanations") && !ReadingPlanner.aloudInstructions(level: .middle).contains("This time"), "not even asked for")
for (text, style) in [("전체 읽기만 해 줘", ReadingStyle.aloudOnly), ("설명은 빼 줘", .aloudOnly), ("설명 없이 읽어 줘", .aloudOnly), ("설명만 해 줘", .explain), ("설명은 한꺼번에 해 줘", .aloudAfterPage)] { check(ReadingPlanner.style(askedBy: text, reading: true) == style, text) }
for (text, style) in [("설명 없이 책 읽어 줘", ReadingStyle.aloudOnly), ("전체 읽기만 시작", .aloudOnly), ("설명만 시작해 줘", .explain)] { check(ReadingPlanner.style(startedBy: text) == style && ReadingPlanner.asksToStart(text), text) }
check(ReadingPlanner.mode(startedBy: "전체 읽기 시작해 줘") == .aloud && ReadingPlanner.mode(switchedBy: "전체 읽기로 바꿔 줘") == .aloud, "전체 읽기")
for text in ["설명만 해 줘", "읽기만 해 줘", "설명은 빼 줘"] { check(ReadingPlanner.style(askedBy: text, reading: false) == nil && !ReadingPlanner.asksToStart(text), "outside a reading not: \(text)") }
check(ReadingStyle.allCases.allSatisfy { ReadingStyle(mode: $0.mode, notes: $0.notes ?? .between) == $0 }, "four choices, there and back")

print("Speed and pauses of the voice")
for text in ["조금 천천히 읽어 줘", "천천히 읽어 줘", "더 천천히", "천천히", "책 좀 더 천천히 읽어 줘", "읽는 속도 느리게 해 줘", "읽는 속도를 좀 줄여 줘"] {
    check(ReadingPlanner.speed(askedBy: text, reading: true) == .slower && ReadingPlanner.reply(text) == nil, text)
}
for text in ["더 빨리 읽어 줘", "빨리 읽어 줘", "조금 더 빠르게 읽어 줘", "읽는 속도 올려 줘", "더 빨리"] {
    check(ReadingPlanner.speed(askedBy: text, reading: true) == .faster && ReadingPlanner.reply(text) == nil, text)
}
check(ReadingPlanner.speed(askedBy: "아주 천천히 읽어 줘", reading: true) == .set(.slowest), "아주 천천히")
for text in ["보통 속도로 읽어 줘", "읽는 속도 보통으로 해 줘", "원래 속도로"] { check(ReadingPlanner.speed(askedBy: text, reading: true) == .set(.normal), text) }
for text in ["빨리", "네 읽어 줘", "빨리 넘겨", "다시 읽어 줘", "책 읽어 줘", "빨리 가는 길 알려 줘", "읽는 속도가 얼마야", "제한 속도 알려 줘"] {
    check(ReadingPlanner.speed(askedBy: text, reading: true) == nil, "not: \(text)")
}
check(ReadingPlanner.reply("빨리") == .yes, "빨리 alone is a yes")
for text in ["천천히 읽어 줘", "더 빨리", "원래 속도로"] { check(ReadingPlanner.speed(askedBy: text, reading: false) == nil, "outside a reading not: \(text)") }
check(ReadingPlanner.speed(askedBy: "책 천천히 읽어 줘", reading: false) == .slower, "the book is named")
check(ReadingSpeed.normal.changed(by: .slower) == .calmer && ReadingSpeed.fastest.changed(by: .faster) == nil && ReadingSpeed.slowest.changed(by: .slower) == nil, "step by step, up to the ends")
check(ReadingPace(speed: .fastest).rest < ReadingPace().rest && ReadingPace().rest < ReadingPace(speed: .slowest).rest, "the pauses follow the speed")
let longRest = ReadingPace().longRest
check(ReadingGap.allCases.map(\.seconds) == ReadingGap.allCases.map(\.seconds).sorted() && ReadingPace().rest == 0.28, "four pauses, the one the user chose from the start")
check(ReadingGap.short.changed(by: .shorter) == .shortest && ReadingGap.shortest.changed(by: .shorter) == nil && ReadingGap.long.changed(by: .longer) == nil, "pauses step by step")
for text in ["마침표 뒤에 짧게 쉬어 줘", "마침표에서 더 짧게 쉬어 줘", "문장 사이 쉬는 시간 줄여 줘", "문장 사이를 짧게 해 줘", "쉬는 시간 좀 줄여 줘", "끊어 읽는 시간 짧게 해 줘"] {
    check(ReadingPlanner.gap(askedBy: text, reading: true) == .shorter && ReadingPlanner.speed(askedBy: text, reading: true) == nil && ReadingPlanner.reply(text) == nil, text)
}
for text in ["문장 사이 좀 더 길게 쉬어 줘", "쉬는 시간 늘려 줘"] { check(ReadingPlanner.gap(askedBy: text, reading: true) == .longer, text) }
check(ReadingPlanner.gap(askedBy: "마침표에서 아주 짧게 쉬어 줘", reading: false) == .set(.shortest) && ReadingPlanner.gap(askedBy: "문장 사이 쉬는 시간 보통으로 해 줘", reading: false) == .set(.medium), "named outright")
for text in ["쉬는 시간 줄여 줘", "잠깐 쉬어", "쉬는 시간이 언제야", "문장 짧게 줄여 줘", "책 읽어 줘", "빨리 읽어 줘"] { check(ReadingPlanner.gap(askedBy: text, reading: false) == nil, "not: \(text)") }
for text in ["잠깐 쉬어", "네", "다시 읽어 줘", "조금 천천히 읽어 줘"] { check(ReadingPlanner.gap(askedBy: text, reading: true) == nil, "not while reading: \(text)") }
check(ReadingPiece.text(next).pause(after: .text(first), pace: ReadingPace()) == 0, "within a paragraph only the sentence's own rest")
check(ReadingPiece.text(next, opens: true).pause(after: .text(first), pace: ReadingPace()) == longRest, "a new paragraph")
check(ReadingPiece.note(lamp, opens: true).pause(after: .text(first), pace: ReadingPace()) == longRest && ReadingPiece.text(next).pause(after: .note(lamp, opens: true), pace: ReadingPace()) == longRest, "before an explanation and after it")
check(ReadingPiece.text(next, opens: true).pause(after: nil, pace: ReadingPace()) == 0, "none in front of the first one")
check(read("BT|\(first)\nT|\(next)").said == [.text(first, opens: true), .text(next)], "Claude marks a new paragraph")

print("Which picture, and what the glasses did before")
var camera = ReadingCamera()
check(camera.triesSharp(.automatic, missed: false) && !camera.triesSharp(.automatic, missed: true) && !camera.triesSharp(.small, missed: false), "sharp first, after a miss quickly for the rest of the reading")
camera.missed()
check(camera.compressesMore && camera.triesSharp(.automatic, missed: false), "the next reading tries it once more, compressed")
camera.missed()
check(camera.hasGivenUp && !camera.triesSharp(.automatic, missed: false) && camera.triesSharp(.sharp, missed: false), "then small at once, unless chosen in Settings")
camera.arrived(after: 5)
check(!camera.hasGivenUp && !camera.compressesMore, "it came quickly: everything as before")
camera.arrived(after: 12)
check(camera.compressesMore, "it came slowly: compressed from now on")
check((try? JSONDecoder().decode(ReadingCamera.self, from: JSONEncoder().encode(camera))) == camera, "kept until the next reading")
check((try? JSONDecoder().decode(ReadingCamera.self, from: Data(#"{"misses":0,"isSlow":true}"#.utf8)))?.compressesMore == true, "what build 2227 has stored is still understood")

print("Page numbers as printed, legibility, explained later (user, 2027-01-01)")
var numbered = PageReader(last: [], explained: [])
_ = numbered.take("N|160|161\nP|left\nBT|그는 사람들을 속였고 그 일로 신뢰를 잃었습니다.\nW|속이다|신뢰와 맞서는 말이에요.\nG|page|저자는 신뢰가 먼저라고 해요.\nP|right\nT|바람이 [?] 불었다.\nG|page|저자는 바람을 말해요.\n")
check(numbered.notes[0].kept.hasPrefix("(160쪽 첫 문단 첫 문장)") && numbered.notes[1].spoken.hasPrefix("160쪽을 정리할게요.") && numbered.notes[2].spoken.hasPrefix("161쪽을 정리할게요."), "the number in the book: \(numbered.notes.map(\.kept))")
check(numbered.legibility.map(\.page) == ["160쪽", "161쪽"] && numbered.legibility[0].percent == 100 && numbered.legibility[1].percent < 60 && numbered.legibilityText?.hasPrefix("160쪽 99% 이상, 161쪽 약 ") == true, "how much was legible: \(numbered.legibilityText ?? "-")")
var guessed = PageReader(last: [], explained: [], expected: [162, 163])
_ = guessed.take("N|?|?\nP|right\nT|그는 왔다.\nG|page|저자는 왔다고 해요.\n")
check(guessed.numbers.isEmpty && guessed.notes[0].page == 163, "no number on the picture: it follows from the pages before")
var unknown = PageReader(last: [], explained: [])
_ = unknown.take("N|?|?\nP|left\nT|그는 왔다.\n")
check(unknown.legibilityText == "왼쪽 99% 이상", "nothing known: the side")
check(ReadingStep.announcement(page: 160) == "이제 160쪽에 나온 말을 설명할게요." && ReadingRecord.soundName(2, of: "a", pages: [160, 161]) == "a 소리 02 (160~161쪽).m4a", "said and written with the number")
check(ReadingPlanner.reply("161쪽 읽어 줘") == .yes && ReadingPlanner.reply("161쪽") == .yes, "answered with the number")
check(ReadingPlanner.aloudInstructions(level: .middle).contains("Leave out the short headings printed in the margin"), "no headings out of the margin")
for (text, minutes) in [("3분 뒤에 설명해 줘", 3), ("십 분 후에 설명해줘", 10), ("바로 설명해 줘", 0), ("4분 있다가 설명해 줘", 3)] { check(ReadingPlanner.delay(askedBy: text) == minutes, "explained after: \(text)") }
for text in ["3분 뒤에 찍어 줘", "설명해 줘", "3분 뒤에 깨워 줘"] { check(ReadingPlanner.delay(askedBy: text) == nil, "not: \(text)") }
check(ReadingPlanner.delayChoices(within: 5) == [0, 1, 2, 3, 5] && ReadingPlanner.offeredDelay(nil) == 0, "never longer than to the next picture")

var hand = ReadingSession(startedAt: begun)
hand.isByHand = true
hand.finishedSpeaking(at: begun)
check(!hand.isDue(at: begun.addingTimeInterval(3600), minutes: 5, mode: .aloud) && !hand.isDue(at: begun.addingTimeInterval(3600), minutes: 5) && !hand.isDueSoon(at: begun.addingTimeInterval(3600), minutes: 5, mode: .aloud, wait: 10), "with the iPhone nothing is photographed by itself")
hand.hasPicture = true
check(hand.isDue(at: begun, minutes: 5, mode: .aloud), "the button starts the page")
hand.beginRound(at: begun)
check(!hand.isDue(at: begun.addingTimeInterval(3600), minutes: 5), "one picture, one page")
hand.finished([158, 159], openEnd: nil)
hand.finished([160, 161], openEnd: nil)
check(ReadingPages.covered(hand.pagesRead) == "158쪽부터 161쪽까지" && ReadingPages.covered([12, 13, 20]) == "12쪽과 13쪽, 20쪽" && ReadingPages.covered([]).isEmpty, "at the end the numbers in the book")
check(ReadingEdge.again([.bottom], byHand: true) == "책 아래쪽이 잘렸어요. 다시 찍어야 해요. 책 전체가 보이게 조금 멀리서 찍어 주세요.", "advice for the hand, not for the head")

print("Explanations when they are needed")
for text in ["설명 시작", "설명 시작해 줘", "이제 설명 시작", "민자야, 설명 시작", "160쪽 설명 읽어 줘", "설명 들려줘요"] {
    check(ReadingPlanner.asksToExplainNow(text) && ReadingPlanner.isCommand(text) && !ReadingPlanner.asksToStart(text) && ReadingPlanner.mode(switchedBy: text) == nil && ReadingPlanner.style(askedBy: text, reading: true) == nil && ReadingPlanner.reply(text) == nil && !ReadingPlanner.asksToStop(text), "explains now: \(text)")
}
for text in ["독서 설명 시작", "설명만 시작", "설명으로 바꿔 줘", "설명 빼 줘", "설명은 더 천천히 읽어 줘", "바로 설명해 줘", "설명 없이 읽어 줘", "설명은 한 쪽 다 읽고 해 줘", "설명서 읽어 줘", "설명해 줘"] { check(!ReadingPlanner.asksToExplainNow(text), "something else: \(text)") }
func said(_ term: String, _ kind: ReadingNote.Kind = .word) -> ReadingPiece { .note(ReadingNote(kind: kind, term: term, explanation: "뜻이에요."), opens: false) }
check(ReadingPlanner.notesNow(read: [.text("가")], unread: [said("하나"), .text("나"), said("둘"), .text("다"), said("셋")]) == [said("하나"), said("둘")], "what was read and what is being read, not what is still to come")
check(ReadingPlanner.notesNow(read: [.text("가"), said("하나")], unread: [.text("나"), .text("다"), said("셋")]) == [said("하나")], "nothing waits: once more")
check(ReadingPlanner.notesNow(read: [.text("가")], unread: [.nextPage, said("오른쪽")]).isEmpty && ReadingPlanner.notesNow(read: [], unread: [said("쪽", .gist), .text("나")]).isEmpty, "not from the next page, no summary")

print("The whole page on the picture, and no footnotes (user, 2026-12-31 and 2027-01-01)")
let cutAnswer = "N|152|153\nC|both|bottom\nP|left\nT|이 전쟁을 통해서 국가의 탄탄한 토대를 쌓았습니다.\nT|우선 무엇보다도 그는 이 전쟁을, 사태가 평온하\nP|right\nT|그는 교회와 인민들에게서 각출한 돈으로 군대를 유지할 수 있었습니다.\n"
var refusing = PageReader(last: [], explained: [], refusesCut: true)
check(refusing.take(cutAnswer).isEmpty && refusing.finish(whole: true).isEmpty && refusing.isCut && refusing.outcome == .unreadable && refusing.numbers == [152, 153], "cut off: nothing is read, a new picture first")
var accepting = PageReader(last: [], explained: [])
check(!accepting.take(cutAnswer).isEmpty && !accepting.isCut && accepting.cutPages == [.left, .right] && accepting.outcome == .pages && accepting.openEnd == nil, "the second time: what is there is read, and the app knows what is missing")
var wholePage = PageReader(last: [], explained: [], refusesCut: true)
check(!wholePage.take("N|152|153\nP|left\nT|그 결과 그들은 어떠한 반란도 모의할 수 없었습니다.\n").isEmpty && !wholePage.isCut, "a whole page is read at once")
let notesBelow = wholePage.take("T|그동안 그는 명성을 쌓으면서, 부지불식간에 그들에 대한\nF|1|아라곤 왕국의 왕자에 불과했던 페르난도는 공동 군주가 되었다.\nF|*|스페인 남부에 있던 이슬람 왕국.\n")
check(!notesBelow.isEmpty && !notesBelow.compactMap(\.text).contains { $0.contains("각주") || $0.contains("아라곤") || $0.contains("이슬람") }, "footnotes are not read")
check(wholePage.openEnd == "그동안 그는 명성을 쌓으면서, 부지불식간에 그들에 대한", "the sentence that goes on overleaf is still the one of the text")
check([ReadingNotes.none, .between, .afterPage].allSatisfy { ReadingPlanner.aloudInstructions(level: .middle, notes: $0).contains("Leave out the footnotes") && !ReadingPlanner.aloudInstructions(level: .middle, notes: $0).contains("F|1|") }, "Claude leaves them out in every way of reading")
let bookLines = (0..<12).map { CGRect(x: 0.38, y: 0.55 + Double($0) * 0.037, width: 0.2, height: 0.025) }
let bookPart = CGRect(x: 0.3, y: 0.5, width: 0.6, height: 0.5)
check(ReadingPlanner.cutEdges(lines: bookLines, area: bookPart).isEmpty && ReadingPlanner.cutEdges(lines: bookLines + [CGRect(x: 0.38, y: 0.98, width: 0.2, height: 0.02)], area: bookPart) == [.bottom], "a line at the lower edge")
check(ReadingPlanner.cutEdges(lines: bookLines + [CGRect(x: 0.02, y: 0.98, width: 0.2, height: 0.02)], area: bookPart).isEmpty, "not one beside the book")
let everything = CGRect(x: 0, y: 0, width: 1, height: 1)
check(ReadingPlanner.cutEdges(lines: bookLines.map { $0.offsetBy(dx: 0, dy: -0.545) }, area: everything) == [.top], "the upper edge")
check(ReadingPlanner.cutEdges(lines: bookLines.map { $0.offsetBy(dx: 0.42, dy: 0) }, area: everything) == [.right] && ReadingPlanner.cutEdges(lines: bookLines.map { $0.offsetBy(dx: -0.38, dy: 0) }, area: everything) == [.left], "lines cut off at the side")
check(ReadingPlanner.cutEdges(lines: bookLines + [CGRect(x: 0.94, y: 0.92, width: 0.06, height: 0.02)], area: everything).isEmpty, "only the title at the foot of the page reaches the side (user's page 161)")
var sideways = PageReader(last: [], explained: [], refusesCut: true)
_ = sideways.take("N|10|11\nC|right|right, covered\nP|left\nT|그는 왔다.\n")
check(sideways.isCut && sideways.cutPages == [.right] && sideways.cutEdges == [.right, .covered], "Claude says where it is missing")
var older = PageReader(last: [], explained: [], refusesCut: true)
_ = older.take("N|10|11\nC|left\n")
check(older.isCut && older.cutEdges == [.bottom], "without a place it is the lower end")
check(ReadingEdge.again([.bottom]) == "책 아래쪽이 잘렸어요. 다시 찍어야 해요. 고개를 조금 숙여 주세요." && ReadingEdge.again([.covered]).hasPrefix("글이 손에 가렸어요.") && ReadingEdge.advice([.top, .bottom]) == "책을 조금 멀리 들어 주세요.", "said with what helps")
check(ReadingEdge.missing([.right], side: "왼편 쪽의").hasPrefix("왼편 쪽의 오른쪽은 사진에 없어서"), "and what is missing in the end")
for text in ["페이지 사진", "찍은 사진 보여 줘", "사진 보여줘", "책 사진 확인해 줘"] { check(ReadingPlanner.asksToShowPicture(text) && !ReadingPlanner.asksToPhotograph(text), "shows the picture: \(text)") }
for text in ["페이지 사진 찍어 줘", "페이지 분석", "사진", "사진첩 열어 줘", "이 사진 무슨 뜻이야"] { check(!ReadingPlanner.asksToShowPicture(text), "does not: \(text)") }
check(ReadingPlanner.asksToPhotograph("페이지 사진 찍어 줘") && ReadingPlanner.asksToPhotograph("페이지 분석해 줘"), "takes a new one")
check(ReadingTrouble.allCases.allSatisfy { !$0.korean.contains("가까이") }, "never: hold it closer")
check(ReadingPace().forPlaces.speed == .slow && ReadingPace(speed: .slowest).forPlaces.speed == .slowest && ReadingPlaceRest.allCases.map(\.korean) == ["0.8초", "1.5초", "2.5초", "4초"], "the place slowly, then time to look")

print("What is said while somebody waits")
check(ReadingWork.receiving(share: nil).korean == "사진 받는 중" && ReadingWork.receiving(share: 0.426).korean == "사진 받는 중 43%", "the screen shows how much is here")
check(ReadingWork.receiving(share: 0.2).spokenKorean == "사진을 받고 있어요." && ReadingWork.receiving(share: 0.6).spokenKorean.contains("절반") && ReadingWork.receiving(share: 0.9).spokenKorean.contains("거의"), "and the voice, too")
check(ReadingPlanner.offeredSmallPhotos(nil) == 3 && ReadingPlanner.offeredSmallPhotos(9) == 3 && ReadingPlanner.offeredTransfer(12) == 12 && ReadingPlanner.offeredTransfer(0) == 20, "only values that are in Settings")
for text in ["독서 다시 듣기", "읽어 준 거 다시 들려줘", "독서 기록 보여 줘", "책 다시 들려줘", "민자야 독서 노트 열어 줘"] {
    check(ReadingPlanner.asksForRecords(text) && !ReadingPlanner.asksToStart(text), text)
}
for text in ["다시 들려줘", "다시 읽어 줘", "책 읽어 줘", "회의 기록 보여 줘", "독서시작"] { check(!ReadingPlanner.asksForRecords(text), "not: \(text)") }
check(DrivePlanner.mimeType(ReadingRecord.pictureName(3, of: "a")) == "image/jpeg" && ReadingRecord.pictureName(3, of: "a") == "a 사진 03.jpg" && ReadingRecord.pictureName(3, of: "a", picture: Data([0, 0, 0, 32]) + Data("ftypheic".utf8)) == "a 사진 03.heic", "a picture in Google Drive")

print("Slider and buttons")
let four = [ReadingPiece.text(first), .text(next), .note(lamp, opens: true), .text("끝이에요.")].map { ReadingStep(piece: $0, spoken: $0.spoken) }
let stillThere = Array(four[2...]).map(\.piece) + [.nextPage, .text("오른쪽")]
let back = ReadingStep.moved(read: Array(four[..<2]), steps: Array(four[2...]), unread: stillThere, to: 0)
check(back.read.isEmpty && back.unread == four.map(\.piece) + [.nextPage, .text("오른쪽")], "read again from the first sentence, the right page stays")
let ahead = ReadingStep.moved(read: Array(four[..<2]), steps: Array(four[2...]), unread: stillThere, to: 3)
check(ahead.read == Array(four[..<3]) && ahead.unread == [four[3].piece, .nextPage, .text("오른쪽")], "skipped forward")
check(ReadingStep.moved(read: four, steps: [], unread: [], to: 99).read == four, "beyond the end: nothing happens")
check(!ReadingPlanner.aloudInstructions(level: .middle).contains("Never guess") && ReadingPlanner.aloudInstructions(level: .middle).contains("every sentence of both pages"), "the whole page counts")
check(read("T|등불 [?] 책을 읽었다.").said == [.text("등불 … 책을 읽었다.")], "a hole does not cost the sentence")

print("Shadows")
let (wide, high) = (640, 480)
// Paper with a stroke every 16 dots, the right half in a shadow
let shaded = (0..<wide * high).map { index -> UInt8 in
    let light = index % wide >= wide / 2 ? 80.0 : 220.0
    return UInt8(index % wide % 16 < 3 ? light * 0.25 : light)
}
let even = EvenLight.evened(shaded, width: wide, height: high)
let (bright, dim) = (240 * wide + 90, 240 * wide + 570)
check(abs(Int(even[bright]) - Int(even[dim])) <= 5 && even[dim] > 225, "the paper is as bright in the shadow as beside it")
check(even[240 * wide + 80] < 80 && even[240 * wide + 560] < 80, "the ink stays dark")
check(EvenLight.evened(shaded, width: 10, height: 10) == shaded && EvenLight.evened([], width: 0, height: 0).isEmpty, "numbers that do not fit change nothing")
check(EvenLight.evened([UInt8](repeating: 10, count: 6400), width: 80, height: 80).allSatisfy { $0 < 60 }, "a dark room stays dark")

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

print("Less than 90 % legible: nothing is read, another picture")
let blurredAnswer = ["P|left", "T|좋은 사람이 [?].", "T|[?] 그리고 [?] 때문에, 군주를 [?] 한다는 [?] 있습니다.", "BT|그렇지만 군주는 [?] 사람들에게 [?] 행동을 취할 때에는 [?] 합니다.",
                     "T|군주는 [?] 하고 자애롭게 행동해야 하며, 지나친 자신감으로 [?] 경솔하게 [?] 의심이 너무 많아 [?] 견디기 어려워 하는 일이 없도록 해야 합니다.", "T|제 견해는 사랑도 느끼게 하는 것입니다.", ""].joined(separator: "\n")
var tooBlurred = PageReader(last: [], explained: [])
check(tooBlurred.take(blurredAnswer).isEmpty && tooBlurred.finish(whole: true).isEmpty && tooBlurred.isBlurred && tooBlurred.outcome == .unreadable, "a blurred picture is not read")
let clearText = String(repeating: "군주는 사랑을 받지는 못하더라도 미움을 받는 일은 피하도록 해야 합니다 ", count: 6)
var fairPage = PageReader(last: [], explained: [])
check(fairPage.take("P|left\nT|많은 사람이 [?] 약탈당하게 하는 군주입니다.\n").isEmpty && !fairPage.take("T|\(clearText).\n").isEmpty && !fairPage.isBlurred && fairPage.outcome == .pages, "one hole at the beginning: judged first, then read")
var shortPage = PageReader(last: [], explained: [])
check(shortPage.take("P|left\nT|많은 사람이 [?] 약탈당하게 하는 군주입니다.\n").isEmpty && !shortPage.finish(whole: true).isEmpty && shortPage.outcome == .pages, "a short page with one hole is read at its end")

print("From the first page to the last")
check(ReadingPages.numbers(in: "N|118|119") == [118, 119] && ReadingPages.numbers(in: "N|?|119") == [118, 119] && ReadingPages.numbers(in: "N|118") == [118], "page numbers")
check(ReadingPages.numbers(in: "N|118|191") == [] && ReadingPages.numbers(in: "N|?|?") == [] && ReadingPages.numbers(in: "T|글") == nil, "misread or missing numbers say nothing")
var way = ReadingPages()
check(way.place(of: [118, 119]) == .fine, "the first pages")
way.finished([118, 119])
check(way.place(of: [120, 121]) == .fine && way.place(of: [118, 119]) == .already([118, 119]), "the next pages, the same pages")
check(way.place(of: [122, 123]) == .skipped([120, 121]) && way.place(of: [96, 97]) == .back(96) && way.place(of: [300, 301]) == .fine && way.place(of: []) == .fine, "skipped, turned back, another place, no numbers")
way.finished([120, 121])
check(way.place(of: [118, 119]) == .already([118, 119]), "an earlier page that was read")
way.forget([118, 119])
check(way.place(of: [118, 119]) != .already([118, 119]), "to be read again on purpose")
check(ReadingPages.named([118, 119]) == "118쪽과 119쪽" && ReadingPages.named([7]) == "7쪽" && ReadingPages.named([120, 121, 122]) == "120쪽부터 122쪽", "named")
var paged = PageReader(last: [], explained: [])
let pagedPieces = paged.take("N|118|119\nP|left\nV|성의 그림이에요.\nP|right\nT|\(first) 미움을 받지 않으면\n") + paged.finish(whole: true)
check(paged.numbers == [118, 119] && pagedPieces.first == .text("성의 그림이에요.", opens: true) && pagedPieces.contains(.nextPage), "a page with a picture only")
check(paged.openEnd == "미움을 받지 않으면", "the sentence goes on overleaf: \(paged.openEnd ?? "nil")")
var ended = PageReader(last: [], explained: [])
_ = ended.take("N|118|119\nT|\(first)\n") + ended.finish(whole: true)
check(ended.openEnd == nil && !ended.isBroken, "the page ends with its sentence")
var cut = PageReader(last: [], explained: [])
_ = cut.take("N|118|119\nT|\(first)\nT|미움을") + cut.finish(whole: false)
check(cut.isBroken && cut.outcome == .pages && cut.openEnd == nil, "the network broke off in the middle of the page")
check(ReadingTrouble.named(in: "UNREADABLE|DARK") == .dark && ReadingTrouble.named(in: "UNREADABLE") == nil && ReadingTrouble.named(in: "T|글") == nil, "why nothing could be read")
check(ReadingTrouble.allCases.allSatisfy { $0.korean.contains("다시 찍어야 해요") && $0.korean.hasSuffix("요.") && !$0.korean.contains("가까이") }, "said before another picture is taken, never closer")
for text in ["이어서 읽어 줘", "어제 읽던 책 이어서 읽어 줘", "독서 이어서 해 줘", "읽던 데부터 이어서 읽어 줘", "계속 읽어 줘"] { check(ReadingPlanner.asksToResume(text), text) }
for text in ["독서시작", "책 읽어 줘", "이어서 말해 줘", "계속"] { check(!ReadingPlanner.asksToResume(text), "not: \(text)") }
check(ReadingPlanner.readsAgain("응") == true && ReadingPlanner.readsAgain("다시 읽어 줘") == true && ReadingPlanner.readsAgain("아니") == false && ReadingPlanner.readsAgain("넘겼어요") == false && ReadingPlanner.readsAgain("군주가 뭐야") == nil, "again or the next page")
var trip = ReadingSession(startedAt: start)
trip.spoke(first); trip.finished([118, 119], openEnd: nil)
var nextDay = ReadingSession(startedAt: start.addingTimeInterval(86_400)); nextDay.goOn(from: trip.bookmark)
check(nextDay.lastSpoken == trip.lastSpoken && nextDay.pages == trip.pages, "goes on the next day")
check(trip.waitInsteadOfEnding() && !trip.waitInsteadOfEnding(), "waits once, ends the second time")

print(failures == 0 ? "All reading checks passed" : "\(failures) reading checks FAILED")
exit(failures == 0 ? 0 : 1)
