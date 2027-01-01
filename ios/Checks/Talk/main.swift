import Foundation

// What is meant for the app while it reads a book, and what is not

var failures = 0
func check(_ isRight: Bool, _ what: String) {
    print(isRight ? "  ok  \(what)" : "  FAIL \(what)")
    if !isRight { failures += 1 }
}
let start = Date(timeIntervalSince1970: 1_800_000_000)
let book = ["인간은 두려움을 불러일으키는 자보다 사랑을 베푸는 자를 해칠 때에 덜 주저합니다. 왜 그럴까요?"]
func heard(_ text: String, outLoud: Bool = false, close: Bool = true) -> ReadingTalk.Wish? {
    var talk = ReadingTalk()
    return talk.heard(text, at: start, own: book, outLoud: outLoud, close: close, names: CallNames(), isCommand: ReadingPlanner.isCommand)
}

print("Questions")
for text in ["이 문장 무슨 뜻이야?", "주저가 뭐야", "군주가 왜 미움을 받아", "쉽게 설명해 줘", "이 사람은 누구예요", "그게 무슨 뜻이에요", "내일 날씨 알려 줘"] {
    check(heard(text) == .question(text), text)
}
check(heard("민자야, 이 문장 무슨 뜻이야?", outLoud: true) == .question("이 문장 무슨 뜻이야?"), "with the name also through the loudspeaker")

print("Commands")
for text in ["조금 천천히 읽어 줘", "더 빨리 읽어 줘", "다시 읽어 줘", "설명 없이 읽어 줘", "독서종료", "설명 수준 고1로 바꿔 줘", "마침표에서 더 짧게 쉬어 줘", "계속 읽어 줘", "다음 페이지", "페이지 분석해 줘"] {
    check(heard(text) == .command(text), text)
}

print("Stop and listen")
for text in ["민자야", "잠깐만", "민자야 잠깐", "멈춰"] { check(heard(text) == .listen && heard(text, outLoud: true) == .listen, text) }

print("Not meant for the app")
for text in ["사랑을 베푸는 자를 해칠 때에", "두려움을 불러 일으키는 자", "왜 그럴까요", "음 그렇구나", "네", "밥 먹었어", "그"] { check(heard(text) == nil, "not: \(text)") }
check(heard("이 문장 무슨 뜻이야", outLoud: true) == nil, "through the loudspeaker only with the name")

check(heard("저녁 언제 먹어", close: false) == nil, "minutes after the last explanation: to someone in the room")
check(heard("민자야 저녁 뭐 먹을까", close: false) == .question("저녁 뭐 먹을까") && heard("더 빨리 읽어 줘", close: false) == .command("더 빨리 읽어 줘"), "the name and a command always count")

print("Cut in two")
var talk = ReadingTalk()
func piece(_ text: String, after seconds: TimeInterval) -> ReadingTalk.Wish? {
    talk.heard(text, at: start.addingTimeInterval(seconds), own: book, outLoud: false, close: true, names: CallNames(), isCommand: ReadingPlanner.isCommand)
}
check(piece("방금 말한 은혜라는 말이", after: 0) == nil && piece("무슨 뜻이야", after: 2) == .question("방금 말한 은혜라는 말이 무슨 뜻이야"), "put together")
check(piece("은혜라는 말이", after: 10) == nil && piece("무슨 뜻이야", after: 20) == .question("무슨 뜻이야"), "not after a long pause")

print("Shall I read on?")
for text in ["네", "응", "다시 읽어 줘", "계속 읽어", "계속해 줘", "이어서 읽어 줘", "읽어 줘"] { check(ReadingPlanner.goesOn(text) == true, text) }
for text in ["아니", "잠깐만", "아니요"] { check(ReadingPlanner.goesOn(text) == false, text) }
check(ReadingPlanner.goesOn("그럼 은혜는 무슨 뜻이야") == nil, "another question")

print("By what is meant, not by fixed words")
let wishes: [(ReadingWish, [String])] = [
    (.stop, ["독서 종류", "독서 좀 종료해 줄래", "이제 책 그만 읽을래", "오늘은 여기까지만 읽자", "책 읽기 끝낼게요", "독서 마무리하자", "이제 그만 읽어도 돼", "책은 이제 덮을래", "오늘은 그만하자", "독서를 끝내고 싶어", "읽는 거 그만해 줘", "독서 마칠까", "이제 여기까지"]),
    (.pause, ["잠깐 멈춰 봐", "잠시만 쉬었다 하자", "책 잠깐만 멈춰", "화장실 갔다 올게", "이따가 다시 읽자", "조금만 쉬자"]),
    (.goOn, ["이제 계속 읽어 줄래", "그럼 이어서 읽어 주세요", "마저 읽어 줄래", "계속 진행해 줘", "다시 이어서 읽자"]),
    (.again, ["아까 그 부분 다시 읽어 줄래", "방금 문장 한 번 더 읽어 줘", "처음부터 다시 읽어 줘", "방금 거 잘 못 들었어", "한 번 더 들려줄래요"]),
    (.explain, ["여기까지 설명해 줄래", "지금까지 읽은 거 설명 좀 해 주세요", "이쪽 좀 설명해 줄래요"]),
    (.nextPage, ["책장 방금 넘겼어", "다음 쪽으로 넘어가 줘", "이제 다음 장 읽어 줄래", "페이지 넘겼으니까 읽어 줘"]),
    (.photograph, ["사진 다시 찍어 줄래", "이 페이지 새로 찍어 주세요", "한 번 더 찍어 볼래"]),
    (.slower, ["너무 빨라", "말을 좀 천천히 해 줄래", "읽는 속도 좀 줄여 줘", "좀 더 느리게 읽어 주세요"]),
    (.faster, ["너무 느려요", "속도를 조금 올려 줘", "좀 빠르게 읽어 줄래"]),
    (.explainSlower, ["설명이 너무 빨라", "설명할 때는 좀 천천히 말해 줘"]),
]
wishes.forEach { wish, texts in
    texts.forEach { text in
        check(ReadingPlanner.isExactCommand(text) || ReadingWish.of(text) == wish, "\(wish): \(text) → \(ReadingWish.of(text).map(\.rawValue) ?? "-")")
        check(heard(text) == .command(text), "done at once: \(text)")
    }
}
print("Questions about the book are none")
for text in ["그가 왜 전쟁을 그만뒀어", "군주가 어떻게 끝났어", "이 나라는 언제 끝났어", "그는 다시 돌아왔어", "백성은 계속 참았대", "책에 나오는 사람이 누구야", "이 장의 뜻이 뭐야", "전쟁을 끝낸 사람이 누구야", "다음 장에는 무슨 내용이 나와",
             "잠시 머문다는 게 무슨 뜻이야", "빨리 망한 나라가 어디야", "그만두다가 무슨 뜻이야", "이 문장 설명해 줘", "설명 그만해 줘", "사랑을 끝내 얻지 못했대", "밥 먹고 계속 잤어", "그 사람은 너무 착해", "설명 말고 읽기만 해 줄래"] {
    check(ReadingWish.of(text) == nil, "not: \(text) → \(ReadingWish.of(text).map(\.rawValue) ?? "-")")
}
check(heard("설명 말고 읽기만 해 줄래") == .question("설명 말고 읽기만 해 줄래") && heard("아까 그 사람 이야기네") == nil, "what only Claude can work out is passed on, talk is not")
print("What Claude chooses ends in a command the app knows")
ReadingWish.allCases.filter { ![.start, .pause, .level, .pictureWait, .showPicture, .resumeBook, .pagesDone].contains($0) }.forEach { wish in
    check(wish.command().map(ReadingPlanner.isExactCommand) == true, "\(wish.rawValue): \(wish.command() ?? "-")")
}
check(ReadingLevel.allCases.allSatisfy { level in ReadingWish.level.command(value: level.korean).flatMap(ReadingPlanner.level) == level }, "every level by its name")
check(ReadingWish.level.command(value: "우주인") == nil && ReadingWish.level.command() == nil && ReadingWish.pictureWait.command() == nil, "an unknown level, a missing value: asked back")
check(ReadingWish.explainDelay.command(value: "5").flatMap(ReadingPlanner.delay) == 5 && ReadingWish.explainDelay.command().flatMap(ReadingPlanner.delay) == ReadingPlanner.onRequest
      && ReadingWish.pictureWait.command(value: "5초").flatMap { ReadingPlanner.wait(askedBy: $0, reading: true) } == .seconds(5), "minutes and seconds")
check(ReadingPlanner.asksToStart(ReadingWish.start.command()!) && ReadingPlanner.asksToResume(ReadingWish.resumeBook.command()!) && ReadingPlanner.asksToShowPicture(ReadingWish.showPicture.command()!) && ReadingPlanner.saysCollected(ReadingWish.pagesDone.command()!), "and the rest")

print("What do you think it means?")
do {
    let sentence = ReadingNote(kind: .sentence, term: "그 결과 그들은", explanation: "원인을 신하에게서 찾는 문장이에요."), word = ReadingNote(kind: .word, term: "혜안", explanation: "꿰뚫어 보는 눈이에요.")
    let all = Set(ReadingField.allCases)
    check(!ReadingGuess.off.asks(about: sentence, asked: 0, fields: all) && ReadingGuess.once.asks(about: sentence, asked: 0, fields: all) && !ReadingGuess.once.asks(about: sentence, asked: 1, fields: all)
          && ReadingGuess.twice.asks(about: word, asked: 1, fields: all) && !ReadingGuess.once.asks(about: word, asked: 0, fields: all) && ReadingGuess.once.asks(about: word, asked: 0, fields: [.vocabulary]), "as often as chosen")
    check(ReadingGuess.question(word, placed: true, first: false) == "어떤 뜻일 것 같으세요?" && ReadingGuess.question(sentence, placed: false, first: true).contains("그 결과 그들은"), "the question names the place when nobody has")
    for text in ["몰라", "잘 모르겠어", "글쎄요", "그냥 설명해 줘", "패스", "음 모르겠는데요", "바로 알려 줘", "무슨 뜻이야"] { check(ReadingGuess.heard(text) == .explain, "explain: \(text)") }
    for text in ["백성은 몰라도 된다는 뜻 같아", "운이 중요하다는 뜻인가", "신하를 잘 뽑으라는 말", "천천히 다가가라는 뜻 같아요", "전쟁을 그만두라는 얘기"] { check(ReadingGuess.heard(text) == .guess(text), "guess: \(text) \(ReadingGuess.heard(text))") }
    for text in ["독서종료", "조금 천천히 읽어 줘", "묻지 말고 바로 설명해 줘"] { check(ReadingGuess.heard(text) == .command, "command: \(text)") }
    for text in ["설명 전에 먼저 물어봐 줘", "설명하기 전에 내 생각 먼저 물어봐 줘", "내 생각 먼저 물어봐 줘"] { check(ReadingGuess.wanted(by: text) == true, "on: \(text)") }
    for text in ["먼저 묻지 마", "묻지 말고 바로 설명해 줘", "이제 내 생각 묻지 말아 줘"] { check(ReadingGuess.wanted(by: text) == false, "off: \(text)") }
    for text in ["설명해 줘", "이 사람은 왜 먼저 물어봤어", "친구한테 물어봐 줘", "그가 뜻을 물어봤어"] { check(ReadingGuess.wanted(by: text) == nil, "neither: \(text)") }
    check(ReadingGuess.isIn("그 결과 그들은 운이 중요하다는 뜻이야?") && !ReadingGuess.isIn("그 결과 그들은 무슨 뜻이야") && !ReadingGuess.isIn("혜안이 뭐야"), "a guess in the question itself")
    check(ReadingGuess.reply("R|그렇게 볼 수 있어요.") == .said("그렇게 볼 수 있어요.") && ReadingGuess.reply("OTHER") == .other && ReadingGuess.reply("음") == .none && ReadingGuess.reply("R|") == .none, "the answer")
}
let styles: [(ReadingWish, ReadingStyle)] = [(.readAndExplain, .aloudBetween), (.explainAfterPage, .aloudAfterPage), (.readOnly, .aloudOnly), (.explainOnly, .explain), (.readMyself, .own)]
check(styles.allSatisfy { ReadingPlanner.style(askedBy: $0.0.command()!, reading: true) == $0.1 }, "the five ways: \(styles.map { ReadingPlanner.style(askedBy: $0.0.command()!, reading: true)?.rawValue ?? "-" })")

print("The book stops while somebody speaks")
func after(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }
func hold(voice: Double, words: (text: String?, at: TimeInterval)?, look: TimeInterval, mayAsk: Bool = true) -> TalkHold.Step {
    var hold = TalkHold(at: start)
    hold.quiet(after: voice, at: after(voice))
    if let words { hold.heard(words.text, at: after(words.at)) }
    return hold.step(at: after(look), mayAsk: mayAsk)
}
check(TalkHold(at: start).step(at: after(3), mayAsk: true) == .wait, "still speaking")
check(hold(voice: 2, words: nil, look: 3) == .wait && hold(voice: 2, words: nil, look: 4) == .askAgain, "a voice without words: asked once more")
check(hold(voice: 2, words: nil, look: 4, mayAsk: false) == .goOn && hold(voice: 0.5, words: nil, look: 2.5) == .goOn, "not again and again, and not for a cough")
check(hold(voice: 2, words: (nil, 2.8), look: 2.9) == .goOn, "the app's own words, or talk to someone else: the book goes on at once")
check(hold(voice: 2, words: ("은혜라는 말이", 2.8), look: 3.5) == .wait, "half a question: a breath is waited for")
check(hold(voice: 2, words: ("은혜가 무슨 뜻인", 2.8), look: 4.3) == .take("은혜가 무슨 뜻인"), "the end misheard: still a question")
check(hold(voice: 2, words: ("밥 먹고 나서 나가자", 2.8), look: 4.3) == .goOn, "not a question")
var endless = TalkHold(at: start)
endless.speaks()
check(endless.step(at: after(12), mayAsk: true) == .goOn, "never stopped for good")
check(TalkSign.thinking("은혜가 무슨 뜻이야").korean == "생각하는 중 · “은혜가 무슨 뜻이야”", "the words are shown")

print(failures == 0 ? "All talk checks passed" : "\(failures) talk checks FAILED")
exit(failures == 0 ? 0 : 1)
