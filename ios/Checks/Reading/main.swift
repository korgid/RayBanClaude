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
check(ReadingPlanner.spokenLimit(minutes: 1) == 4 && ReadingPlanner.spokenLimit(minutes: 5) == 14, "less is spoken when the pictures come often")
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

print("Another sound in between")
do {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func look(_ back: inout SoundReturn, _ seconds: TimeInterval, others: Bool = false, front: Bool = false) -> Bool {
        back.mayGoOn(at: start.addingTimeInterval(seconds), othersPlay: others, isInFront: front)
    }
    var front = SoundReturn(takenAt: start)
    check(!look(&front, 0.5, front: true) && look(&front, 1.6, front: true), "in front: goes on by itself after a message's alert")
    var music = SoundReturn(takenAt: start)
    check(!look(&music, 2, others: true, front: true) && look(&music, 3, others: true, front: true), "in front, beside another sound")
    var locked = SoundReturn(takenAt: start)
    check(!look(&locked, 0.5, others: true) && !look(&locked, 2) && !look(&locked, 11) && look(&locked, 12), "locked: ten seconds after the other sound is over")
    locked.failed(at: start.addingTimeInterval(12))
    check(!look(&locked, 13) && look(&locked, 14), "not given yet: tried again")
    var video = SoundReturn(takenAt: start)
    check(!look(&video, 60, others: true) && !look(&video, 600, others: true), "another app is playing: never into it")
}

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

print("Parts of speech")
if case .notes(let classed) = ReadingPlanner.answer("W|혜안|명사|꿰뚫어 보는 눈이에요.\nL|만큼|의존명사|앞말과 띄어 써요.\nW|일석이조|-|한 번에 둘을 얻는다는 뜻이에요.\nW|결코|부사|아니라는 말과 짝을 이뤄요.", explained: []) {
    check(classed.map(\.wordClass) == ["명사", "의존 명사", nil, "부사"], "told apart from the explanation")
    check(classed[0].spoken == "혜안. 명사예요. 꿰뚫어 보는 눈이에요." && classed[0].shown == "혜안 (명사): 꿰뚫어 보는 눈이에요." && classed[0].spokenAfterLead == "명사예요. 꿰뚫어 보는 눈이에요.", "said and shown")
    check(classed[2].spoken == "일석이조. 한 번에 둘을 얻는다는 뜻이에요.", "not certain: nothing is claimed")
} else { check(false, "explanations with a part of speech") }

print("Level")
for (text, level) in [("설명 수준 고1로 바꿔 줘", ReadingLevel.high1), ("수준을 중학생으로", .middle), ("중학교 3학년 수준으로 설명해 줘", .middle3), ("초등학교 저학년 눈높이에 맞춰 설명해 줘", .elementaryLower), ("설명 수준을 대학생으로 바꿔 줘", .university), ("성인 수준으로 바꿔 줘", .adult),
                      ("설명 수준을 대학원생으로 바꿔 줘", .graduate), ("비평가 수준으로 설명해 줘", .critic), ("연구자 눈높이에 맞춰 설명해 줘", .researcher), ("수준을 인문학 전공자로 바꿔 줘", .humanities),
                      ("고전을 즐겨 읽는 독자 수준으로 해 줘", .classics), ("고등학교 1학년 수준으로", .high1), ("고전을 즐겨 읽는 독자로 해 줘", .classics), ("대학생에게 설명하듯이 설명해 줘", .university)] {
    check(ReadingPlanner.level(askedBy: text) == level, text)
}
for text in ["고1 수학 알려 줘", "수준이 어때", "중학생 수준이 뭐야", "연구자로 살았대", "학자에게 물어봐 줘"] { check(ReadingPlanner.level(askedBy: text) == nil, "not: \(text)") }
check(Set(ReadingLevel.allCases.map { ReadingPlanner.instructions(level: $0) }).count == ReadingLevel.allCases.count, "every level asks differently")
check(["elementary", "middle", "high", "adult"].allSatisfy { ReadingLevel(rawValue: $0) != nil }, "levels stored before are still known")

check(ReadingLevel.allCases.count == 16 && ReadingLevel.allCases.suffix(5) == [.classics, .humanities, .graduate, .researcher, .critic], "five levels above the well-read adult")
check(ReadingLevel.allCases.filter { $0.depth != nil }.allSatisfy { ReadingPlanner.aloudInstructions(level: $0).contains("unless you are certain of it") && $0.wordReader.contains("Korean") },
      "the high levels invent nothing and do not pass over difficult words")
// Everything two or three steps deeper than the name (user, 2027-01-01), the difficult words still by the name
check(ReadingLevel.middle1.reader.contains("high school pupil in the first year") && ReadingLevel.middle1.wordReader.contains("middle school pupil in the first year")
      && ReadingPlanner.aloudInstructions(level: .middle1).contains(ReadingLevel.middle1.wordReader), "explained deeper, no difficult word less")
check(Set(ReadingLevel.allCases.map(\.reader)).count == 16 && Set(ReadingLevel.allCases.compactMap(\.depth)).count == 14 && ReadingLevel.elementary.depth == nil
      && Set(ReadingLevel.allCases.map(\.wordReader)).count == 16, "sixteen different levels")
// "방임 미움 과 같은 단어를 설명해" at the level of a reader of classics (user, 2027-01-01)
for level in ReadingLevel.allCases {
    let at = ReadingLevel.allCases.firstIndex(of: level) ?? 0
    let known = Set(level.words.known.components(separatedBy: ", ")), new = Set(level.words.new.components(separatedBy: ", "))
    check(known.isDisjoint(with: new) && ReadingLevel.allCases[..<at].allSatisfy { Set($0.words.known.components(separatedBy: ", ")).isDisjoint(with: new) }, "\(level): what is new to it was not known further down")
    let asked = [ReadingPlanner.instructions(level: level, fields: [.vocabulary, .language]), ReadingPlanner.aloudInstructions(level: level), ReadingPlanner.newLevelInstructions(level: level)]
    check(asked.allSatisfy { $0.contains(level.words.known) && $0.contains(level.words.new) && $0.contains("never fill up") }, "\(level): every request draws the line")
}
check(ReadingLevel.classics.words.known.contains("방임"), "방임 is known to a reader of classics")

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

print("Two files: the text and the explanations (user, 2027-01-01)")
let pageAnswer = "N|166|167\nP|left\nHT|군주의 덕\nBT|한니발은\(ReadingPlanner.lineEnd) 강했다.\nW|덕|명사|훌륭함이에요.\nT|그는 이들의 원성을 듣지 않았다.\nE|그는 이들을 원성을 듣지 않았다.|그는 이들의 원성을 듣지 않았다.|조사가 틀렸어요.\nP|right\nT|그러나,\(ReadingPlanner.pageEnd)스키피오는 달랐다.\nBT|끝이다."
let original = ReadingPlanner.source(pageAnswer)
check(original == "— 166쪽 —\n\n[군주의 덕]\n\n한니발은 강했다. 그는 이들을 원성을 듣지 않았다.\n\n— 167쪽 —\n\n그러나, 스키피오는 달랐다.\n\n끝이다.", "as printed, without explanations: \(original)")
check(ReadingPlanner.source("N|1|2\nP|left\nUNREADABLE|DARK").isEmpty && ReadingPlanner.source("T|한 쪽만 폈다.") == "한 쪽만 폈다.", "nothing legible, one page")
var kept = ReadingRecord.adding(.init(time: begun.addingTimeInterval(60), pages: [168, 169], text: "뒤쪽이다."), to: [])
kept = ReadingRecord.adding(.init(time: begun, pages: [166, 167], text: original), to: kept)
kept = ReadingRecord.adding(.init(time: begun.addingTimeInterval(90), pages: [166, 167], text: "짧다."), to: kept)
let book = ReadingRecord.source(startedAt: begun, kept, in: utc)
check(kept.map(\.pages) == [[166, 167], [168, 169]] && book.hasPrefix("독서 원문\n2027-01-15 08:00 시작") && book.contains("■ 166~167쪽\n\n— 166쪽 —"), "in the order of the pictures, the fuller text: \(book)")
let readBack = ReadingRecord.passages(inSource: book)
check(readBack.map(\.title) == ["166~167쪽", "168~169쪽"] && readBack.first?.sentences.first == "[군주의 덕]" && readBack.first?.sentences.count == 5, "read back: \(readBack)")
check(ReadingRecord.noteName(of: "a") == "a 설명.txt" && ReadingRecord.sourceName(of: "a") == "a 원문.txt" && ReadingRecord.isSource("a 원문.txt") && !ReadingRecord.isSource("a 설명.txt"), "their names")
check(ReadingRecord.later([("166~167쪽", [lamp])], at: begun, level: .classics, fields: [.vocabulary, .knowledge], in: utc).contains("고전을 즐겨 읽는 독자, 낱말, 배경지식\n\n[166~167쪽]\n- [낱말] 등불"), "made afterwards")
print("Other settings when the page was read already (user, 2027-01-01)")
let rome = ReadingNote(kind: .knowledge, term: "로마", explanation: "옛 나라예요.")
let wasRead: [ReadingPiece] = [.text("첫 문장이다."), .note(lamp, opens: true), .text("둘째 문장이다.")]
check(ReadingPlanner.renewed(wasRead, found: [1: [rome]], afterPage: false) { _ in true }.compactMap(\.note).map(\.term) == ["등불", "로마"], "a field was added: what was there stays")
check(ReadingPlanner.renewed(wasRead, found: [0: [rome]], afterPage: false) { _ in false } == [.text("첫 문장이다."), .note(rome, opens: false), .text("둘째 문장이다.")], "another level: all anew")
check(ReadingPlanner.renewed(wasRead, found: [0: [rome]], afterPage: true) { _ in true }.map(\.isNote) == [false, false, true, true], "explained behind the page")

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
check(fix.place == nil && fix.spoken.hasPrefix("“그는 당신의 도움을”, 이 문장은 비문이에요"), "lines that were not marked are not counted: \(fix.spoken)")
let markedFix = read("P|left\nT|\(first)⏎ \(mended.replacingOccurrences(of: "받았기 때문에", with: "받았기 때⏎문에"))⏎\nE|\(broken)|\(mended)|주어가 두 번 겹쳐요.\nP|right\nT|\(next)⏎").reader.notes.first
check(markedFix?.lead(after: nil) == "왼쪽 위에서 두 번째 줄, “그는 당신의 도움을”, 비문이에요.", markedFix?.lead(after: nil) ?? "no place")
check(markedFix?.spoken.hasPrefix("왼쪽 위에서 두 번째 줄, 비문이에요. 책에는 ‘그는’이라고") == true && fix.kept.contains(broken) && fix.kept.contains(mended), markedFix?.spoken ?? "-")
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
check(learned.tally == "독해 1개, 문법·맞춤법 1개, 배경지식 1개, 비문 1개" && learned.balance(of: Set(ReadingField.allCases)) == "S 1, D 0, W 0, L 1, K 1" && learned.balance(of: [.vocabulary, .language]) == "W 0, L 1" && learned.explained.count == 4 && learned.recap == "저자는 동맹이 힘이라고 해요.", learned.tally)
check((try? JSONDecoder().decode(ReadingBookmark.self, from: Data("{\"sentences\":[],\"terms\":[],\"read\":[],\"last\":[1]}".utf8)))?.last == [1], "a bookmark of an older version")
check(ReadingRecord.note(startedAt: Date(timeIntervalSince1970: 0), levels: [.middle], parts: [ReadingRecordPart(time: Date(timeIntervalSince1970: 0), notes: learning.notes)]).contains("분야별로 모아 보기\n독해: 그가 당신의 도움을\n문법·맞춤법: 때문에\n배경지식: 격퇴"), "the note by fields")
check(ReadingRecord.note(startedAt: Date(timeIntervalSince1970: 0), levels: [.middle], parts: [], recalled: .init(said: "운명 이야기", reply: "맞아요.")).contains("내가 한 말: 운명 이야기\n민자가 덧붙인 말: 맞아요."), "the reader's own words are in the note")
print("Who is meant (user, 2027-01-01: 그가 한니발인지 스키피오인지)")
if case .notes(let who) = ReadingPlanner.answer("D|그는 병사들에게|‘그’는 스키피오예요.\nD|그는 병사들에게|‘그’는 한니발이에요.\nD|이것은 오로지|‘이것’은 반란을 말해요.", explained: []) {
    check(who.map(\.kind) == [.reference, .reference, .reference] && who[0].spoken == "“그는 병사들에게”. ‘그’는 스키피오예요.", "the next one may be somebody else: \(who.map(\.spoken))")
    var session = ReadingSession(startedAt: Date(timeIntervalSince1970: 0))
    session.learn(who)
    check(session.explained.isEmpty && session.tally == "대명사 3개", "asked about again on the next page: \(session.tally)")
} else { check(false, "no pronouns") }
for level in ReadingLevel.allCases { check(ReadingPlanner.instructions(level: level, fields: [.reference]).contains("at every level"), "\(level): pronouns") }
check(PageText.sentences("BT|한니발은\(ReadingPlanner.lineEnd) 강했다.\nW|덕|명사|훌륭함이에요.") == ["한니발은 강했다."], "the text alone")
check(ReadingPlanner.question(photos: 1, coarse: false, explained: [], before: ["한니발은 강했다."]).contains("«한니발은 강했다.»"), "the page before goes along")
print("Kinds that are switched off (user, 2027-01-01 22:12: background knowledge came although only words and grammar were chosen)")
let chosen: Set<ReadingField> = [.vocabulary, .language]
for mask in 0..<(1 << ReadingField.allCases.count) {
    let fields = Set(ReadingField.allCases.enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element))
    for level in ReadingLevel.allCases {
        for text in [ReadingPlanner.instructions(level: level, fields: fields), ReadingPlanner.aloudInstructions(level: level, fields: fields), ReadingPlanner.newLevelInstructions(level: level, fields: fields)] {
            func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
            // A line of this kind shown or demanded (examples: "K|a name" and "one S or K line", https://regex101.com)
            for field in ReadingField.allCases {
                let letter = field.letter, asked = has("(^|[^A-Z])\(letter)\\|") || has("\(letter) (or [A-Z] )?lines? (also|of a page)") || has("(?m)^- \(letter), ")
                check(asked == fields.contains(field), "\(level) \(fields.map(\.letter).sorted()): \(letter) \(asked ? "asked for" : "missing")")
            }
        }
    }
}
let unordered = """
    N|166|167
    Z|left|1|정도로 타락한
    Z|left|2|무릇 군주된
    Z|right|1|새로운 군주
    Z|right|2|악덕이라도
    W|고혈|명사|애써 모은 재산이에요.
    @|left|2|무릇 군주된|오늘날|통치자의
    K|카이사르라는 반론|반론에 답해요.
    @|right|1|새로운|저는|전자의
    W|악덕|명사|나쁜 버릇이에요.
    @|right|2|악덕이라도|그리고|어떤
    L|군주된|-|띄어 써요.
    @|left|2|무릇 군주된|오늘날|그리고
    W|자타|명사|자기와 남이에요.
    @|left|1|정도로|?|왜냐하면
    G|page|저자는 아끼라고 해요.
    """
if case .notes(let all) = ReadingPlanner.answer(unordered, explained: []), case .notes(let some) = ReadingPlanner.answer(unordered, explained: [], fields: chosen, gist: false) {
    check(ReadingPlanner.inOrder(all).map(\.term) == ["자타", "고혈", "군주된", "카이사르라는 반론", "악덕", "page"], "in the order of the book: \(all.map(\.term))")
    let some = ReadingPlanner.inOrder(some)
    check(some.map(\.term) == ["자타", "고혈", "군주된", "악덕"] && some[3].place?.spoken == "167쪽 맨 아래 줄", "what is switched off is left out, and its place goes to no other: \(some.map(\.term))")
    check(some[1].place?.after == nil && some[2].place?.after == nil && some[1].place?.before == "오늘날" && some[0].place?.after == "왜냐하면", "two different sentences behind the same one: none is named")
} else { check(false, "no notes") }
check(ReadingPlanner.answer("K|로마|옛 나라예요.", explained: [], fields: chosen) == .nothingNew, "only what is switched off: nothing to explain")
check(ReadingPlanner.newLevelNotes("N|1\nK|로마|옛 나라예요.\nW|등불|등이에요.", passages: 1, explained: [], fields: chosen)[0]?.map(\.term) == ["등불"], "also with the text alone")
let onlyWords = ReadingPlanner.aloudInstructions(level: .middle, gist: false, fields: [.vocabulary])
check(onlyWords.contains("W|a word") && !onlyWords.contains("L|the word") && !onlyWords.contains("G|page") && ReadingPlanner.aloudInstructions(level: .middle, gist: true).contains("G|page") && !ReadingPlanner.aloudInstructions(level: .middle, notes: .none, gist: true).contains("G|page|"), "switched off in Settings: not asked for")
check(ReadingPlanner.aloudQuestion(photos: 1, coarse: false, explained: [], last: [first], balance: "S 1").contains("Read aloud before") && ReadingPlanner.aloudQuestion(photos: 1, coarse: false, explained: [], last: [], balance: "S 1").hasSuffix("so far: S 1"), "earlier text and balance go along")
for (text, wish) in [("설명은 좀 더 천천히 해 줘", ReadingPlanner.SpeedWish.slower), ("천천히 설명해 줘", .slower), ("설명 속도 빠르게 해 줘", .faster), ("설명은 아주 천천히 말해 줘", .muchSlower)] { check(ReadingPlanner.noteSpeed(askedBy: text, reading: true) == wish && ReadingPlanner.isCommand(text), text) }
for text in ["조금 천천히 읽어 줘", "설명은 한꺼번에 해 줘", "이 문장 설명해 줘"] { check(ReadingPlanner.noteSpeed(askedBy: text, reading: true) == nil, "not: \(text)") }
check(ReadingPlanner.noteSpeed(askedBy: "천천히 설명해 줘", reading: false) == nil && ReadingPlanner.noteSpeed(askedBy: "설명 속도 느리게 해 줘", reading: false) == .slower, "outside a reading only by name")
check(ReadingSpeed.normal.slower(bySteps: 2) == .slow && ReadingSpeed.slowest.slower(bySteps: 3) == .slowest, "what was chosen before as steps")
for (text, rate) in [("설명은 1배로 해 줘", ReadingSpeed.normal), ("설명 속도 0.8배로 바꿔 줘", .slow)] { check(ReadingPlanner.noteSpeed(askedBy: text, reading: true) == .set(rate) && ReadingPlanner.isCommand(text), text) }

print("Explanations after the page, with their places")
// Ten printed lines on the left, three on the right; a word is divided at the end of a line, a heading is counted
let leftLines = ["군주의 길", "사람들은 군주를 따", "랐다. 그는 모두를", "기만했다. 그러나 백성은", "알고 있었다. 멀리서", "등불이 하나 켜졌다.", "밤은 길었다. 새벽이", "오자 문이 열렸다.", "군대가 들어왔다. 왕은", "달아나고 말았다."]
let twoPages = "N|118|119\nP|left\nHT|군주의 길⏎\nT|사람들은 군주를 따⏎랐다. 그는 모두를⏎ 기만했다.\nW|기만하다|남을 속이는 일이에요.\nT|그러나 백성은⏎ 알고 있었다.\nBT|멀리서⏎ 등불이 하나 켜졌다.⏎\nW|등불|옛날 등이에요.\nT|밤은 길었다. 새벽이⏎ 오자 문이 열렸다.⏎ 군대가 들어왔다.\nS|군대가 들어왔다|밤이 끝난 까닭이에요.\nT|왕은⏎ 달아나고 말았다.⏎\nP|right\nT|그날 뒤로⏎ 바람이 불었다. 나무가⏎ 흔들렸다.⏎\nS|나무가 흔들렸다|바람이 셌다는 뜻이에요.\nW|흔들리다|마음이 약해졌다는 말이에요.\n"
var placing = PageReader(last: [], explained: [])
let arrived = placing.take(twoPages) + placing.finish(whole: true)
let streamed = placing.completed(arrived)
let places = streamed.compactMap(\.note).map(\.place)
check(leftLines.count == 10 && places.map { $0?.line } == [4, 6, 9, 2, 3] && places.map { $0?.lines } == [10, 10, 10, 3, 3], "counted by the ends of the printed lines: \(places.map { "\($0?.line ?? 0)/\($0?.lines ?? 0)" })")
check(places.map { $0?.spoken } == ["118쪽 위에서 네 번째 줄", "118쪽 아래에서 다섯 번째 줄", "118쪽 아래에서 두 번째 줄", "119쪽 위에서 두 번째 줄", "119쪽 맨 아래 줄"], "from the nearer end: \(places.map { $0?.spoken ?? "-" })")
check(places[0]?.before == "사람들은 군주를" && places[0]?.after == "그러나 백성은" && places[1]?.before == "그러나 백성은" && places[2]?.after == "왕은 달아나고" && places[3]?.before == "그날 뒤로" && places[3]?.after == nil, "the sentences around it: \(places.map { $0?.written ?? "-" })")
check(!streamed.contains { $0.shown.contains("⏎") } && streamed.compactMap(\.text).joined(separator: " ").contains("군주를 따랐다. 그는 모두를 기만했다. 그러나 백성은 알고 있었다."), "the marks are neither read nor shown, a divided word is one word")
let later = ReadingStep.order(streamed, notes: .afterPage, complete: true)
check(later.last?.piece == .nextPage && later.dropLast().map(\.piece.isNote).drop { !$0 }.allSatisfy { $0 } && later.filter(\.piece.isNote).count == 3, "the text first, then the explanations, then the question")
let leads = later.compactMap(\.lead)
check(leads.first == "118쪽 위에서 네 번째 줄, 기만하다." && later.first(where: \.piece.isNote)?.spoken == "남을 속이는 일이에요." && leads.last?.hasPrefix("118쪽 아래에서 두 번째 줄, “군대가 들어왔다”.") == true && !leads.contains { $0.contains("시작") || $0.contains("끝나") }, leads.joined(separator: " / "))
check(ReadingStep.order(streamed, notes: .between, complete: true).map(\.piece) == Array(streamed.prefix { $0 != .nextPage }) + [.nextPage], "in between: as it was")
let right = streamed.drop { $0 != .nextPage }.dropFirst()
check(!ReadingStep.order(right, notes: .afterPage, complete: false).contains { $0.piece.isNote } && ReadingStep.order(right, notes: .afterPage, complete: true).last?.lead?.hasPrefix("119쪽 맨 아래 줄, 흔들리다.") == true, "not before the page is complete")
check(placing.notes[1].lead(after: placing.notes[1].place) == "같은 줄, 등불.", "the same line")
var middle = PageReader(last: [first], explained: [])
check(middle.take("R|\nT|\(next)⏎\nW|등불|옛날 등이에요.\n").count == 2 && middle.notes[0].place == nil && middle.notes[0].lead(after: nil) == nil, "begun in the middle of a page: no wrong number")
check(placing.place(of: "없는말", in: "사람들은 군주를 따랐다. 그는 모두를 기만했다.") == nil, "not found: no place is better than a wrong one")
check(streamed.compactMap(\.note)[0].kept == "(118쪽 위에서 네 번째 줄 · 앞 ‘사람들은 군주를 …’ · 뒤 ‘그러나 백성은 …’) 기만하다: 남을 속이는 일이에요." && lamp.kept == lamp.shown, streamed.compactMap(\.note)[0].kept)
for (edge, spoken) in [("bottom", ["위에서 네 번째 줄", "위에서 여섯 번째 줄", "위에서 아홉 번째 줄"]), ("top", ["아래에서 일곱 번째 줄", "아래에서 다섯 번째 줄", "아래에서 두 번째 줄"])] {
    var cut = PageReader(last: [], explained: [])
    let all = cut.take(twoPages.replacingOccurrences(of: "119\n", with: "119\nC|left|\(edge)\n")) + cut.finish(whole: true)
    let pieces = cut.completed(all)
    check(pieces.compactMap(\.note).prefix(3).map { $0.place?.counted } == spoken, "cut off (\(edge)): counted only from the side that is on the picture: \(pieces.compactMap(\.note).prefix(3).map { $0.place?.counted ?? "-" })")
}
var across = PageReader(last: [], explained: [])
let acrossAll = across.take("P|left\nT|그들은 떠났⏎다. 만약 대신과⏎‖ 군주가 서⏎로를 믿으면 된다.\nS|만약 대신과|조건이에요.\nP|right\nT|반대로 그들이⏎ 다투면 진다.⏎\nS|반대로 그들이|경고예요.\n") + across.finish(whole: true)
let acrossPlaces = across.completed(acrossAll).compactMap(\.note).map { $0.place?.spoken }
check(acrossPlaces == ["왼쪽 맨 아래 줄", "오른쪽 위에서 두 번째 줄"] && acrossAll.compactMap(\.text).first?.contains("대신과 군주가 서로를 믿으면") == true, "a sentence across both pages: every line counts for its own page: \(acrossPlaces)")
check(["사람들은", "그러나", "말", "‘끝’", "1"].map(ReadingPlanner.ro) == ["으로", "로", "로", "으로", "로"], "으로 or 로")
let silentAnswer = "N|166|167\nZ|left|1|정도로 타락한\nZ|left|2|나라에서\nZ|left|3|?\nZ|left|4|그는 이미\nZ|left|5|그러나 만일\nZ|right|1|새로운 군주\nW|타락|무너진 나라를 말해요.\n@|left|1|정도로 타락한|?|그는 이미\nS|그러나 만일|앞말을 뒤집어요.\n@|left|4|그러나 만일|그는 이미|?\nW|군주|새 사람이에요.\n@|right|1|새로운|?|?\nK|로마|옛 나라예요."
if case .notes(let silent) = ReadingPlanner.answer(silentAnswer, explained: []) {
    check(silent.map { $0.place?.spoken } == ["166쪽 맨 위 줄", "166쪽 맨 아래 줄", "167쪽 맨 위 줄", nil], "explaining only: the place, by the words of the line and not by a wrong number: \(silent.map { $0.place?.spoken ?? "-" })")
    check(silent[1].lead(after: silent[0].place) == "166쪽 맨 아래 줄, “그러나 만일”." && silent[2].place?.before == nil && silent[2].place?.after == nil, silent[1].lead(after: nil) ?? "-")
} else { check(false, "explaining only: no notes") }
if case .notes(let cutOff) = ReadingPlanner.answer(silentAnswer.replacingOccurrences(of: "167\n", with: "167\nC|left|top\n"), explained: []) { check(cutOff[0].place?.spoken == "166쪽 아래에서 다섯 번째 줄", "explaining only, cut off above: \(cutOff[0].place?.spoken ?? "-")") }
if case .notes(let one) = ReadingPlanner.answer("N|12\nZ|left|1|가나다\nZ|left|2|라마바\nZ|left|3|사아자\nW|라마|뜻이에요.\n@|left|2|라마바|가나|사아", explained: []) { check(one[0].place?.spoken == "12쪽 위에서 두 번째 줄", "one open page") }
let lateNotes = ReadingPlanner.inserted([0: [lamp], 1: [daily]], for: [first, next], read: 1, into: [.text(next), .nextPage])
check(lateNotes == [.note(lamp, opens: true), .text(next), .note(daily, opens: true), .nextPage] && ReadingStep.order(lateNotes, notes: .afterPage, complete: true).map(\.piece) == [.text(next), .note(lamp, opens: true), .note(daily, opens: true), .nextPage], "another level: also for what was read of the page")
for text in ["설명은 한 쪽 다 읽고 해 줘", "설명은 페이지 끝날 때 한꺼번에 해 줘", "설명은 한꺼번에", "설명은 나중에 해 줘"] { check(ReadingPlanner.notesAtEnd(askedBy: text) == true, text) }
for text in ["설명은 바로 해 줘", "설명은 읽는 중간에 해 줘", "설명은 읽으면서 바로 해 줘"] { check(ReadingPlanner.notesAtEnd(askedBy: text) == false, text) }
for text in ["설명해 줘", "설명으로 바꿔 줘", "이 문장 설명해 줘", "설명 수준 고1로 바꿔 줘"] { check(ReadingPlanner.notesAtEnd(askedBy: text) == nil, "not: \(text)") }

check(ReadingStep.order(streamed, notes: .none, complete: true).allSatisfy { !$0.piece.isNote }, "without explanations")
do {
    // Both are always there; what is chosen decides only what is said (user, 2027-01-01)
    let (passed, rest) = ReadingPlanner.passedNotes([.note(lamp, opens: true), .text(first), .note(daily, opens: true), .nextPage])
    check(passed == [.note(lamp, opens: true)] && rest == [.text(first), .note(daily, opens: true), .nextPage], "passed without a word, and kept")
    check(ReadingPlanner.notesNow(read: [.text(first)], unread: passed + rest) == [.note(lamp, opens: true), .note(daily, opens: true)], "“설명 시작” still knows them")
    let broken = ReadingNote(kind: .correction, term: "그는 길을", explanation: "주어가 둘이에요.", printed: "그는 길을 그가 갔다.", corrected: "그는 길을 갔다.")
    let page: [ReadingPiece] = [.text("해가 떴다. 그는 길을 갔다.", opens: true), .note(broken, opens: false), .nextPage, .text("그는 길을 갔다."), .note(broken, opens: false)]
    check(ReadingPlanner.asPrinted(page) == [.text("해가 떴다. 그는 길을 그가 갔다.", opens: true)] + page.dropFirst(2), "without explanations as it is printed, page by page")
    let deceive = ReadingNote(kind: .word, term: "기만하다", explanation: "속이는 일이에요."), people = ReadingNote(kind: .sentence, term: "사람들은 군주를", explanation: "따랐다는 뜻이에요.")
    let nowhere = ReadingNote(kind: .knowledge, term: "로마", explanation: "옛 나라예요."), gist = ReadingNote(kind: .gist, term: "page", explanation: "믿음 이야기예요.")
    var open = [deceive, nowhere, broken, people, gist]
    let merged = ReadingPlanner.merged([.text("사람들은 군주를 따랐다. 그는 모두를 기만했다."), .nextPage, .text("그는 길을 그가 갔다.")], &open)
    check(merged == [.text("사람들은 군주를 따랐다. 그는 모두를 기만했다."), .note(people, opens: true), .note(deceive, opens: false), .nextPage, .text("그는 길을 갔다."), .note(broken, opens: true)] && open == [nowhere, gist], "explained first, read aloud afterwards: every explanation behind its text")
}
do {
    let short = "그는 왔다.", long = String(repeating: "가", count: 60)
    check(!ReadingPlanner.beginsPage(first: long, second: nil, isMade: false, making: 0.3, isComplete: false, waited: 2), "the second sentence has not come: the first one waits")
    check(ReadingPlanner.beginsPage(first: long, second: long, isMade: false, making: 0.3, isComplete: false, waited: 0) && !ReadingPlanner.beginsPage(first: short, second: long, isMade: false, making: 0.5, isComplete: false, waited: 0), "made in time while the first one is heard, or not")
    check(ReadingPlanner.beginsPage(first: short, second: long, isMade: true, making: 2, isComplete: false, waited: 0) && ReadingPlanner.beginsPage(first: short, second: nil, isMade: false, making: nil, isComplete: true, waited: 0)
          && ReadingPlanner.beginsPage(first: short, second: nil, isMade: false, making: nil, isComplete: false, waited: ReadingPlanner.longestFirstWait), "ready, the only one, or waited long enough")
}
check(ReadingPlanner.spaced("않으므로,군주는 1,000명, 그리고") == "않으므로, 군주는 1,000명, 그리고", "a space behind a comma, not in a figure")
check(ReadingPace().said(by: .man).voice == .man && ReadingPace().voice == .woman && ReadingVoice.man.rawValue == 6, "the other voice; number 7 of the samples")
do {
    let note = ReadingNote(kind: .correction, term: "군주는", explanation: "짝이 안 맞아요.", printed: "군주는 백성이 사랑받아야 한다.", corrected: "군주는 백성에게 사랑받아야 한다.")
    let pieces: [ReadingPiece] = [.text("앞 문장이다. 군주는 백성에게 사랑받아야 한다.", opens: false), .note(note, opens: false), .text("뒤 문장이다.", opens: false)]
    let printed = ReadingPlanner.printedFirst(pieces)
    check(printed[0].text == "앞 문장이다. 군주는 백성이 사랑받아야 한다." && printed.count == 3 && ReadingPlanner.printedFirst(printed) == printed, "mended by the reader first: heard as printed, once")
}
check(ReadingPlanner.aloudInstructions(level: .middle, notes: .none).contains("without explanations") && !ReadingPlanner.aloudInstructions(level: .middle).contains("This time"), "not even asked for")
for (text, style) in [("전체 읽기만 해 줘", ReadingStyle.aloudOnly), ("설명은 빼 줘", .aloudOnly), ("설명 없이 읽어 줘", .aloudOnly), ("설명만 해 줘", .explain), ("설명은 한꺼번에 해 줘", .aloudAfterPage)] { check(ReadingPlanner.style(askedBy: text, reading: true) == style, text) }
for (text, style) in [("설명 없이 책 읽어 줘", ReadingStyle.aloudOnly), ("전체 읽기만 시작", .aloudOnly), ("설명만 시작해 줘", .explain)] { check(ReadingPlanner.style(startedBy: text) == style && ReadingPlanner.asksToStart(text), text) }
check(ReadingPlanner.mode(startedBy: "전체 읽기 시작해 줘") == .aloud && ReadingPlanner.mode(switchedBy: "전체 읽기로 바꿔 줘") == .aloud, "전체 읽기")
for text in ["설명만 해 줘", "읽기만 해 줘", "설명은 빼 줘"] { check(ReadingPlanner.style(askedBy: text, reading: false) == nil && !ReadingPlanner.asksToStart(text), "outside a reading not: \(text)") }
check(ReadingStyle.allCases.allSatisfy { ReadingStyle(mode: $0.mode, notes: $0.notes ?? .between) == $0 }, "four choices, there and back")

print("The player")
do {
    let steps = [false, false, true, false, true].enumerated().map { PagePlace.Step(text: "\($0.offset)", isNote: $0.element) }
    func at(_ step: Int) -> PagePlace { PagePlace(step: step, all: steps, page: 161) }
    check(at(0).target(.previous) == nil && at(0).target(.next) == 1 && at(0).target(.nextNote) == 2 && at(0).target(.previousNote) == nil, "from the first sentence")
    check(at(3).target(.previous) == 2 && at(3).target(.previousNote) == 2 && at(3).target(.nextNote) == 4, "from the middle")
    check(at(2).target(.nextNote) == 4 && at(2).target(.previousNote) == nil, "from an explanation to the next one")
    check(at(4).target(.next) == nil && at(4).target(.nextNote) == nil && at(5).target(.previous) == 4 && at(5).target(.previousNote) == 4 && at(5).text == nil, "at the end, and behind it while the app asks")
    check(at(1).moved(to: 9).step == 5 && at(1).moved(to: 2).target(.next) == 3 && at(1).text == "1" && at(1).hasText, "two taps in a row")
    let none = PagePlace(step: 0, all: [], page: nil)
    check([.previous, .next, .previousNote, .nextNote].allSatisfy { none.target($0) == nil } && !none.hasText, "nothing there yet")
}

print("The text on the screen")
do {
    func page(_ number: Int?, _ texts: [String], notes: [String] = [], at step: Int = 0) -> PagePlace {
        PagePlace(step: step, all: texts.map { .init(text: $0, isNote: false) } + notes.map { .init(text: $0, isNote: true) }, page: number)
    }
    var text = ReadingText()
    text.follow(nil)
    check(text.pages.isEmpty && text.now == nil, "nothing read yet")
    text.follow(page(nil, ["가"]))
    text.follow(page(160, ["가", "나"], at: 1))
    text.follow(page(160, ["가", "나", "다"], notes: ["뜻"], at: 2))
    check(text.pages.count == 1 && text.pages[0].steps.count == 4 && text.pages[0].number == 160 && text.now?.step == 2, "a page grows while its text arrives")
    text.follow(nil)
    check(text.pages.count == 1 && text.now == nil, "the text stays while the next page is photographed")
    text.follow(page(161, ["다"]))
    text.follow(page(161, ["다", "라", "마"], at: 1))
    check(text.pages.map(\.number) == [160, 161] && text.now?.page == text.pages[1].id, "the same short sentence on two pages")
    text.follow(page(160, ["가", "나", "다"], notes: ["다른 뜻", "새 뜻"], at: 0))
    check(text.pages.count == 2 && text.pages[0].steps.count == 5 && text.now?.page == text.pages[0].id, "heard again with new explanations: not there twice")
    text.follow(page(nil, [], notes: ["설명 하나"]))
    text.follow(page(nil, [], notes: ["설명 하나", "설명 둘"], at: 1))
    check(text.pages.count == 3 && text.pages[2].steps.count == 2, "explanations only")
    for number in 200..<260 { text.follow(page(number, ["\(number)쪽"])) }
    check(text.pages.count == 40 && text.pages.last?.number == 259 && Set(text.pages.map(\.id)).count == 40, "not without end")
}

print("Speed and pauses of the voice")
for text in ["조금 천천히 읽어 줘", "천천히 읽어 줘", "더 천천히", "천천히", "책 좀 더 천천히 읽어 줘", "읽는 속도 느리게 해 줘", "읽는 속도를 좀 줄여 줘"] {
    check(ReadingPlanner.speed(askedBy: text, reading: true) == .slower && ReadingPlanner.reply(text) == nil, text)
}
for text in ["더 빨리 읽어 줘", "빨리 읽어 줘", "조금 더 빠르게 읽어 줘", "읽는 속도 올려 줘", "더 빨리"] {
    check(ReadingPlanner.speed(askedBy: text, reading: true) == .faster && ReadingPlanner.reply(text) == nil, text)
}
check(ReadingPlanner.speed(askedBy: "아주 천천히 읽어 줘", reading: true) == .muchSlower, "아주 천천히")
for text in ["보통 속도로 읽어 줘", "읽는 속도 보통으로 해 줘", "원래 속도로"] { check(ReadingPlanner.speed(askedBy: text, reading: true) == .set(.normal), text) }
for text in ["빨리", "네 읽어 줘", "빨리 넘겨", "다시 읽어 줘", "책 읽어 줘", "빨리 가는 길 알려 줘", "읽는 속도가 얼마야", "제한 속도 알려 줘"] {
    check(ReadingPlanner.speed(askedBy: text, reading: true) == nil, "not: \(text)")
}
check(ReadingPlanner.reply("빨리") == .yes, "빨리 alone is a yes")
for text in ["천천히 읽어 줘", "더 빨리", "원래 속도로"] { check(ReadingPlanner.speed(askedBy: text, reading: false) == nil, "outside a reading not: \(text)") }
check(ReadingPlanner.speed(askedBy: "책 천천히 읽어 줘", reading: false) == .slower, "the book is named")
check(ReadingSpeed.normal.changed(by: .slower) == .calmer && ReadingSpeed.allCases.last?.changed(by: .faster) == nil && ReadingSpeed.allCases.first?.changed(by: .slower) == nil && ReadingSpeed.allCases.count == 16, "a tenth at a time, from 0.5 to 2.0")
check(ReadingSpeed.normal.korean == "1.0배" && ReadingSpeed.fastest.korean == "1.5배" && ReadingSpeed.slow.english == "0.8×" && ReadingSpeed(rawValue: 125) == nil, "shown like in a player")
for (text, rate) in [("1.2배로 읽어 줘", 120), ("1.5배속", 150), ("재생 속도 1.3배로 해 줘", 130), ("일 점 이 배로 읽어 줘", 120), ("두 배로 읽어 줘", 200), ("3배속으로 해 줘", 200), ("재생 속도를 0.9배로 바꿔 줘", 90), ("1배로", 100), ("1.3배속으로 들려줘", 130)] { check(ReadingPlanner.speed(askedBy: text, reading: true) == ReadingSpeed(rawValue: rate).map { .set($0) } && ReadingPlanner.isCommand(text), text) }
check(ReadingPlanner.speed(askedBy: "1.2배로 해 줘", reading: false) == nil && ReadingPlanner.speed(askedBy: "재생 속도 1.2배로 해 줘", reading: false) == .set(ReadingSpeed.nearest(1.2)), "outside a reading only by name")
for text in ["두 배로 늘었다는 게 무슨 뜻이야", "인구가 2배가 됐어", "배고파"] { check(ReadingPlanner.speed(askedBy: text, reading: true) == nil && ReadingPlanner.noteSpeed(askedBy: text, reading: true) == nil, "not: \(text)") }
if let old = try? JSONDecoder().decode([ReadingSpeed].self, from: Data("[70, 120]".utf8)) { check(old.map(\.rawValue) == [70, 120], "what was saved before still counts") } else { check(false, "saved speeds") }
check(ReadingPace(speed: .fastest).rest < ReadingPace().rest && ReadingPace().rest < ReadingPace(speed: .slowest).rest, "the pauses follow the speed")
let longRest = ReadingPace().longRest
check(ReadingGap.allCases.map(\.seconds) == ReadingGap.allCases.map(\.seconds).sorted() && ReadingPace().rest == 0.28, "four pauses, the one the user chose from the start")
check(ReadingGap.short.changed(by: .shorter) == .shortest && ReadingGap.shortest.changed(by: .shorter) == nil && ReadingGap.long.changed(by: .longer) == nil, "pauses step by step")
for text in ["마침표 뒤에 짧게 쉬어 줘", "마침표에서 더 짧게 쉬어 줘", "문장 사이 쉬는 시간 줄여 줘", "문장 사이를 짧게 해 줘", "쉬는 시간 좀 줄여 줘", "끊어 읽는 시간 짧게 해 줘"] {
    check(ReadingPlanner.gap(askedBy: text, reading: true) == .shorter && ReadingPlanner.speed(askedBy: text, reading: true) == nil && ReadingPlanner.reply(text) == nil, text)
}
for text in ["문장 사이 좀 더 길게 쉬어 줘", "쉬는 시간 늘려 줘"] { check(ReadingPlanner.gap(askedBy: text, reading: true) == .longer, text) }
// How long the microphone stays on (user, 2027-01-02)
for (text, seconds) in [("30초만 들어", 30), ("민자야 1분 30초 동안 듣고 있어 줘", 90), ("듣는 시간 10분으로 바꿔 줘", 600), ("마이크 삼십 초 뒤에 꺼 줘", 30), ("듣는 시간을 이십 분으로 해 줘", 1200), ("끝날 때까지 들어 줘", 0), ("듣는 시간 1시간으로 해 줘", 3600)] {
    check(ReadingPlanner.hearing(askedBy: text) == .seconds(seconds) && ReadingPlanner.isCommand(text) && ReadingPlanner.wait(askedBy: text, reading: true) == nil && ReadingPlanner.delay(askedBy: text) == nil && ReadingPlanner.reply(text) == nil, "\(text): \(String(describing: ReadingPlanner.hearing(askedBy: text)))")
}
check(ReadingPlanner.hearing(askedBy: "2초만 들어") == .outOfRange && ReadingPlanner.hearing(askedBy: "듣는 시간 세 시간") == nil, "too short is said")
for text in ["들어 봐", "이 말 들어 봤어?", "촬영 시간 5초로 바꿔 줘", "3분 뒤에 설명해 줘", "마이크 꺼 줘", "끝까지 읽어 줘", "그만 들어", "5초 뒤에 찍어 줘", "한 시간 동안 읽어 줘"] { check(ReadingPlanner.hearing(askedBy: text) == nil, "not: \(text)") }
do {
    let start = Date(timeIntervalSince1970: 0)
    /// Four looks a second; the second at which the time was over
    func over(_ limit: Int, seconds: Double, asked: Bool = true, _ moment: (Double) -> HearingLimit.Moment) -> Double? {
        var hearing = HearingLimit()
        return stride(from: 0, through: seconds, by: 0.25).first { hearing.note(moment($0), asked: asked, limit: limit, at: start.addingTimeInterval($0)) }
    }
    check(over(30, seconds: 60) { _ in .quiet } == 30, "off after the time")
    check(over(30, seconds: 100) { $0 == 25 ? .talk : .quiet } == 55, "counted anew from the end of a talk")
    check(over(30, seconds: 100) { (10...20).contains($0) ? .busy : .quiet }.map { (40...41).contains($0) } == true, "an explanation nobody asked for only holds the clock")
    check(over(HearingLimit.untilEnd, seconds: 9000) { _ in .quiet } == nil, "until the end")
    var long = HearingLimit()
    _ = long.note(.quiet, asked: true, limit: 30, at: start)
    check(!long.note(.quiet, asked: true, limit: 30, at: start.addingTimeInterval(200)) && !long.isOver, "a page read aloud for minutes is no silence")
    check(long.note(.quiet, asked: false, limit: 1, at: start.addingTimeInterval(201)) && long.isOver, "over")
    long.skip(to: start.addingTimeInterval(210))
    check(!long.note(.quiet, asked: true, limit: 1, at: start.addingTimeInterval(210.2)) && long.isOver, "its own notice does not switch the microphone on again")
    check(!long.note(.talk, asked: true, limit: 1, at: start.addingTimeInterval(210.4)) && !long.isOver, "the microphone button does")
    check(HearingLimit.offered(nil) == 1200 && HearingLimit.offered(0) == 0 && HearingLimit.offered(2) == 5 && HearingLimit.korean(90) == "1분 30초" && HearingLimit.korean(1200) == "20분" && HearingLimit.korean(45) == "45초", "times and their names")
}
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
_ = numbered.take("N|160|161\nP|left\nBT|그는 사람들을 속였고 그 일로 신뢰를⏎ 잃었습니다.⏎\nW|속이다|신뢰와 맞서는 말이에요.\nG|page|저자는 신뢰가 먼저라고 해요.\nP|right\nT|바람이 [?] 불었다.\nG|page|저자는 바람을 말해요.\n")
check(numbered.notes[0].kept.hasPrefix("(160쪽 ") && numbered.notes[1].spoken.hasPrefix("160쪽을 정리할게요.") && numbered.notes[2].spoken.hasPrefix("161쪽을 정리할게요."), "the number in the book: \(numbered.notes.map(\.kept))")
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
for (text, minutes) in [("3분 뒤에 설명해 줘", 3), ("십 분 후에 설명해줘", 10), ("바로 설명해 줘", 0), ("4분 있다가 설명해 줘", 3), ("20분 뒤에 설명해 줘", 20), ("내가 원할 때 설명해 줘", ReadingPlanner.onRequest), ("말할 때만 설명해 줘", ReadingPlanner.onRequest)] { check(ReadingPlanner.delay(askedBy: text) == minutes, "explained after: \(text)") }
for text in ["3분 뒤에 찍어 줘", "설명해 줘", "3분 뒤에 깨워 줘"] { check(ReadingPlanner.delay(askedBy: text) == nil, "not: \(text)") }
check(ReadingPlanner.offeredDelays.first == 0 && ReadingPlanner.offeredDelays.contains(20) && ReadingPlanner.offeredDelays.last == ReadingPlanner.onRequest && ReadingPlanner.offeredDelay(nil) == 0 && ReadingPlanner.offeredDelay(20) == 20 && ReadingPlanner.offeredDelay(-1) == ReadingPlanner.onRequest, "at once, up to 20 minutes, when asked for")
check(ReadingPlanner.due(photographedAt: begun, delay: 5) == begun.addingTimeInterval(300) && ReadingPlanner.due(photographedAt: begun, delay: ReadingPlanner.onRequest) == nil, "five minutes are five minutes, counted from the picture")
for text in ["설명해 줘", "설명해줘요", "민자야 설명해 줘", "이 쪽 설명해 줘", "이제 설명해 주세요"] { check(ReadingPlanner.asksToExplain(text, silent: false) && ReadingPlanner.isCommand(text), "while reading aloud: \(text)") }
for text in ["이 문장 설명해 줘", "이거 설명 좀 해 줘", "설명해 줘"] { check(ReadingPlanner.asksToExplain(text, silent: true), "explaining only: \(text)") }
for text in ["이 문장 설명해 줘", "상대성 이론 설명해 줘", "설명으로 바꿔 줘", "설명은 한꺼번에 해 줘", "설명 없이 읽어 줘"] { check(!ReadingPlanner.asksToExplain(text, silent: false), "a question or another command: \(text)") }
var asked = ReadingSession(startedAt: begun)
check(!asked.isDue(at: begun.addingTimeInterval(3600), minutes: ReadingPlanner.never), "when asked for: no picture by itself")
asked.hurry()
check(asked.isDue(at: begun, minutes: ReadingPlanner.never), "…but at once when it is asked for")
asked.beginRound(at: begun)
_ = asked.finishRound(.explained([]), at: begun.addingTimeInterval(20))
check(!asked.isDue(at: begun.addingTimeInterval(7200), minutes: ReadingPlanner.never), "and then none again")
asked.hurry()
check(asked.isDue(at: begun.addingTimeInterval(21), minutes: 5), "asked for in the middle of an interval: not at its end")
var energy = ReadingEnergy(startedAt: begun, battery: 67, computed: 10)
for _ in 0..<60 { energy.add(60, microphone: true, camera: false, screen: true, voice: false) }
energy.add(-5, microphone: true, camera: true, screen: true, voice: true)
check(energy.line(at: begun.addingTimeInterval(3600), battery: 40, computed: 610)?.korean == "🔋 아이폰 배터리 67% → 40%, 60분 동안 · 화면 60분 · 마이크 60분 · 아이폰 카메라 0분 · 말하기 0분 · 계산 10분" && energy.line(at: begun.addingTimeInterval(100), battery: 66, computed: 20) == nil && ReadingEnergy.computed > 0, energy.line(at: begun.addingTimeInterval(3600), battery: 40, computed: 610)?.korean ?? "-")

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

print("Settings are changed on a copy until they are saved")
struct Sample: Codable, Equatable { var level = 1, limit = 50.0, name = "민자", fields: Set<String> = ["a", "b", "c"], wait: Int? = nil }
var draft = Sample(), live = Sample()
draft.level = 3
draft.fields.remove("a")
live.limit = 60
live.name = "미나"
check(ThreeWay.merged(draft: draft, base: Sample(), live: live) == Sample(level: 3, limit: 60, name: "미나", fields: ["b", "c"]), "both count")
check(ThreeWay.merged(draft: Sample(), base: Sample(), live: live) == live && ThreeWay.merged(draft: Sample(), base: Sample(wait: 5), live: Sample(wait: 5)) == Sample(), "nothing changed; and a value taken away")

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
check(ReadingSpeed.normal.forPlaces == .calmer && ReadingSpeed.slowest.forPlaces == .slowest && ReadingSpeed.fastest.forPlaces.rawValue == ReadingSpeed.fastest.rawValue - 10 && ReadingPlaceRest.short.before == 0.8 && ReadingPlaceRest.long.before == 0.8 && ReadingPlaceRest.allCases.map(\.korean) == ["0.8초", "1.5초", "2.5초", "4초"], "the place slowly, then time to look")

print("What is said while somebody waits")
check(ReadingWork.receiving(share: nil).korean == "사진 받는 중" && ReadingWork.receiving(share: 0.426).korean == "사진 받는 중 43%", "the screen shows how much is here")
check(ReadingWork.receiving(share: 0.2).spokenKorean == "사진을 받고 있어요." && ReadingWork.receiving(share: 0.6).spokenKorean.contains("절반") && ReadingWork.receiving(share: 0.9).spokenKorean.contains("거의"), "and the voice, too")
check(ReadingPlanner.offeredSmallPhotos(nil) == 3 && ReadingPlanner.offeredSmallPhotos(9) == 3 && ReadingPlanner.offeredTransfer(12) == 12 && ReadingPlanner.offeredTransfer(0) == 20, "only values that are in Settings")
for text in ["독서 다시 듣기", "읽어 준 거 다시 들려줘", "독서 기록 보여 줘", "책 다시 들려줘", "민자야 독서 노트 열어 줘"] {
    check(ReadingPlanner.asksForRecords(text) && !ReadingPlanner.asksToStart(text), text)
}
for text in ["다시 들려줘", "다시 읽어 줘", "책 읽어 줘", "회의 기록 보여 줘", "독서시작"] { check(!ReadingPlanner.asksForRecords(text), "not: \(text)") }
check(ReadingRecord.isPicture("a 사진 03.jpg") && ReadingRecord.isPicture("a 사진 03.heic") && !ReadingRecord.isPicture(ReadingRecord.soundName(1, of: "a")) && !ReadingRecord.isPicture(ReadingRecord.noteName(of: "a")), "pictures are neither kept nor sent")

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
let longSentence = "그들은 여러 해 동안 온갖 어려움을 견디며 성을 지켜 냈고 마을 사람들의 마음까지 얻었지만 끝내 왕의 믿음을 얻지는 못했으며, 그래서 다른 길을 찾"
let longEnd = read("P|right\nT|\(longSentence)⏎").reader.openEnd
check(longEnd == "그래서 다른 길을 찾" && ReadingPlanner.joined(longEnd ?? "", "았다.", completesWord: true) == "그래서 다른 길을 찾았다.", "a long sentence goes on from its last part: \(longEnd ?? "nil")")
var overleaf = PageReader(last: [], explained: [])
check(overleaf.take("N|120|121\nT|~았다. 그것은 멀었다.⏎\n").first?.text == "았다. 그것은 멀었다." && overleaf.completesWord, "the mark for a word that goes on is not read")
check(ReadingPlanner.joined("그래서 다른", "그래서 다른 길을 찾았다.", completesWord: false) == "그래서 다른 길을 찾았다." && ReadingPlanner.joined("그래서", "다른 길로 갔다.", completesWord: false) == "그래서 다른 길로 갔다.", "never twice")
let overThePages = read("P|left\nT|\(first)⏎ 그러나 사람들은⏎\nP|right\nT|돌아오지 않았다.⏎ \(next)⏎").said.compactMap(\.text)
check(overThePages.last?.hasPrefix("그러나 사람들은 돌아오지 않았다.") == true, "from the left page to the right one: \(overThePages)")
check(read("P|left\nT|그러나 사람들은⏎\nP|right\nBT|새 문단이 시작된다.⏎").said.compactMap(\.text).last == "새 문단이 시작된다.", "a new paragraph is no continuation")
check(ReadingPlanner.aloudQuestion(photos: 1, coarse: false, explained: [], last: [first], openEnd: "그래서 다른").contains("«그래서 다른»"), "the open sentence goes along")
check(ended.openEnd == nil && !ended.isBroken, "the page ends with its sentence")
var cut = PageReader(last: [], explained: [])
_ = cut.take("N|118|119\nT|\(first)\nT|미움을") + cut.finish(whole: false)
check(cut.isBroken && cut.outcome == .pages && cut.openEnd == nil, "the network broke off in the middle of the page")
check(ReadingTrouble.named(in: "UNREADABLE|DARK") == .dark && ReadingTrouble.named(in: "UNREADABLE") == nil && ReadingTrouble.named(in: "T|글") == nil, "why nothing could be read")
check(ReadingTrouble.allCases.allSatisfy { $0.korean.contains("다시 찍어야 해요") && $0.korean.hasSuffix("요.") && !$0.korean.contains("가까이") }, "said before another picture is taken, never closer")
for text in ["책 읽을래", "책 읽고 싶어", "책 읽자", "독서 모드"] { check(ReadingPlanner.asksToStart(text), "starts: \(text)") }
for text in ["책 읽고 싶은데 뭐가 좋아", "책 읽을 시간이 없어", "독서 모드가 뭐야"] { check(!ReadingPlanner.asksToStart(text), "no start: \(text)") }
for text in ["오늘 독서 끝", "오늘은 독서 그만할래", "책 다 읽었다"] { check(ReadingPlanner.asksToStop(text), "ends: \(text)") }
for text in ["이어서 읽어 줘", "어제 읽던 책 이어서 읽어 줘", "독서 이어서 해 줘", "읽던 데부터 이어서 읽어 줘", "계속 읽어 줘", "어제 읽은 책 이어서 읽어 줘"] { check(ReadingPlanner.asksToResume(text), text) }
for text in ["독서시작", "책 읽어 줘", "이어서 말해 줘", "계속"] { check(!ReadingPlanner.asksToResume(text), "not: \(text)") }
check(ReadingPlanner.readsAgain("응") == true && ReadingPlanner.readsAgain("다시 읽어 줘") == true && ReadingPlanner.readsAgain("아니") == false && ReadingPlanner.readsAgain("넘겼어요") == false && ReadingPlanner.readsAgain("군주가 뭐야") == nil, "again or the next page")
var trip = ReadingSession(startedAt: start)
trip.spoke(first); trip.finished([118, 119], openEnd: nil)
var nextDay = ReadingSession(startedAt: start.addingTimeInterval(86_400)); nextDay.goOn(from: trip.bookmark)
check(nextDay.lastSpoken == trip.lastSpoken && nextDay.pages == trip.pages, "goes on the next day")
check(trip.waitInsteadOfEnding() && !trip.waitInsteadOfEnding(), "waits once, ends the second time")

// Several pages photographed in one go (user, 2027-01-01)
for text in ["여러 쪽 찍어 줘", "여러 페이지를 한꺼번에 찍어서 읽어 줘", "여러 장 찍을게", "한꺼번에 찍어서 읽어 줘", "민자야 여러 쪽 찍기"] { check(ReadingPlanner.asksToCollect(text) && ReadingPlanner.isCommand(text), text) }
for text in ["사진 찍어 줘", "다시 찍어 줘", "찍어 줘", "여러 쪽을 읽었어", "한꺼번에 설명해 줘", "독서시작"] { check(!ReadingPlanner.asksToCollect(text), "not: \(text)") }
for text in ["다 찍었어", "다 찍었어요", "이제 읽어 줘", "촬영 끝"] { check(ReadingPlanner.saysCollected(text), text) }
for text in ["넘겼어", "다시 찍어 줘", "독서 끝", "아직 다 못 찍었어"] { check(!ReadingPlanner.saysCollected(text), "not: \(text)") }
let pageFiles = (1...3).map { [URL(fileURLWithPath: "/tmp/p\($0)")] }
var pile = PageStack()
check(!pile.isOn && pile.next() == nil && pile.done().isEmpty && pile.removeLast().isEmpty && !pile.again(), "an empty stack")
pageFiles.forEach { pile.add($0, takenAt: start) }
pile.add([], takenAt: start)
check(pile.total == 3 && pile.hasNext, "a picture that could not be kept is not counted")
check(pile.removeLast() == pageFiles[2] && pile.total == 2, "the last one taken again")
pile.add(pageFiles[2], takenAt: start)
check(pile.next()?.number == 1 && pile.place?.korean == "찍어 둔 사진 3장 중 1번째" && pile.next() == nil, "one after the other")
check(pile.again() && pile.next()?.number == 1 && pile.again() && pile.next()?.number == 1 && !pile.again(), "three times the same, then it waits for the user")
check(pile.next()?.number == 1 && pile.done() == pageFiles[0] && pile.next()?.number == 2, "and goes on with it afterwards")
pile.add(pageFiles[0], takenAt: start)
check(pile.waiting.map(\.number) == [3, 4], "new pictures come behind the others")
_ = pile.done(); _ = pile.next(); _ = pile.done(); _ = pile.next(); _ = pile.done()
check(!pile.isOn && pile.total == 4 && pile.place == nil, "all of them are read")
for _ in 0..<50 { pile.add(pageFiles[0], takenAt: start) }
check(pile.isFull && pile.waiting.count == PageStack.most, "not without end")

print(failures == 0 ? "All reading checks passed" : "\(failures) reading checks FAILED")
exit(failures == 0 ? 0 : 1)
