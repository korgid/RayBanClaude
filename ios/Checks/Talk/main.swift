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
for text in ["민자야", "잠깐만", "민자야 잠깐"] { check(heard(text) == .listen && heard(text, outLoud: true) == .listen, text) }

print("Stop until the user wants it to go on")
for text in ["멈춰", "멈춤", "설명 멈춰 줘", "읽기 정지", "정지해 줘", "일시 정지", "이제 좀 멈춰 봐", "민자야 설명 정지"] {
    for outLoud in [false, true] {
        if case .command(let words)? = heard(text, outLoud: outLoud) { check(ReadingWish.of(words) == .pause, text) } else { check(false, text) }
    }
}
for text in ["정지된 시간", "멈춰 버린 군대", "전쟁을 멈춰 달라고 했대", "설명해 줘"] { check(!ReadingWish.asksToHold(text), "no stop: \(text)") }
print("The app's own hint")
let hint = "설명을 준비했어요. 필요할 때 “설명해 줘”라고 말해 주세요."
func afterHint(_ text: String) -> ReadingTalk.Wish? {
    var talk = ReadingTalk()
    return talk.heard(text, at: start, own: [hint], outLoud: false, close: true, names: CallNames(), isCommand: ReadingPlanner.isCommand)
}
check(afterHint("설명해 줘") == .command("설명해 줘"), "the user's answer to the hint counts")
for text in ["설명을 준비했어요. 필요할 때 설명해 줘라고 말해 주세요.", "필요할 때 설명해 줘라고 말해 주세요", "설명해 줘라고 말해 주세요"] { check(afterHint(text) == nil, "its echo does not: \(text)") }
check(ReadingWish.namesExplaining("이쪽 좀 풀어서 설명해 줄래") && !ReadingWish.namesExplaining("티비 좀 꺼 줘") && !ReadingWish.namesExplaining("이거 뭐야"), "Claude explains the page only when that was asked for")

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
    (.stop, ["독서 종류", "독서 좀 종료해 줄래", "이제 책 그만 읽을래", "오늘은 여기까지만 읽자", "책 읽기 끝낼게요", "독서 마무리하자", "이제 그만 읽어도 돼", "책은 이제 덮을래", "오늘은 그만하자", "독서를 끝내고 싶어", "읽는 거 그만해 줘", "독서 마칠까", "이제 여기까지", "그만 읽어", "이제 그만 읽어"]),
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
check(ReadingLevel.allCases.allSatisfy { level in ReadingWish.level.command(value: level.korean).flatMap { ReadingPlanner.level(askedBy: $0) } == level }, "every level by its name")
check(ReadingWish.level.command(value: "우주인") == nil && ReadingWish.level.command() == nil && ReadingWish.pictureWait.command() == nil, "an unknown level, a missing value: asked back")
check(ReadingWish.explainDelay.command(value: "5").flatMap(ReadingPlanner.delay) == 5 && ReadingWish.explainDelay.command().flatMap(ReadingPlanner.delay) == ReadingPlanner.onRequest
      && ReadingWish.pictureWait.command(value: "5초").flatMap { ReadingPlanner.wait(askedBy: $0, reading: true) } == .seconds(5), "minutes and seconds")
check(ReadingPlanner.asksToStart(ReadingWish.start.command()!) && ReadingPlanner.asksToResume(ReadingWish.resumeBook.command()!) && ReadingPlanner.asksToShowPicture(ReadingWish.showPicture.command()!) && ReadingPlanner.saysCollected(ReadingWish.pagesDone.command()!), "and the rest")

print("What do you think it means?")
do {
    let sentence = ReadingNote(kind: .sentence, term: "그 결과 그들은", explanation: "원인을 신하에게서 찾는 문장이에요."), word = ReadingNote(kind: .word, term: "혜안", explanation: "꿰뚫어 보는 눈이에요.")
    let all = Set(ReadingField.allCases)
    let rule = ReadingNote(kind: .language, term: "오랫동안", explanation: "오래와 동안이 만난 말이에요."), story = ReadingNote(kind: .knowledge, term: "로마", explanation: "옛 나라예요.")
    func asks(_ guess: ReadingGuess, _ note: ReadingNote, _ asked: Int, _ fields: Set<ReadingField>, ahead: Bool = false) -> Bool { guess.asks(about: note, asked: asked, fields: fields, sentenceAhead: ahead) }
    check(!asks(.off, sentence, 0, all) && asks(.once, sentence, 0, all) && !asks(.once, sentence, 1, all) && asks(.twice, word, 1, all) && !asks(.once, word, 0, all, ahead: true), "as often as chosen")
    check(asks(.once, word, 0, all) && asks(.once, word, 0, [.vocabulary, .language]), "no sentence on this page: a word, so that the question comes at all")
    check(asks(.once, rule, 0, [.language]) && asks(.once, story, 0, [.knowledge, .language]) && !asks(.once, rule, 0, [.vocabulary, .language]), "only grammar or background chosen: about these")
    check(ReadingGuess.question(rule, placed: true, first: false) == "왜 이렇게 쓸까요?", "asked so that it can be answered")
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

print("Copying, the author, mending, some days later")
do {
    for text in ["필사하자", "민자야 필사할래", "이 쪽에서 필사할 문장 하나 불러 줘", "받아쓰기하자", "이제 필사 시작하자", "좋은 문장 하나 필사해 보자"] { check(CopySentence.asks(text), text) }
    for text in ["필사가 무슨 뜻이야", "필사적으로 막았다는 거야", "필사는 왜 좋아", "문장 불러 줘"] { check(!CopySentence.asks(text), "not: " + text) }
    for (text, start) in [("필사하자", CopySentence.Start.open), ("민자야 필사할래", .open), ("내가 고른 문장 필사할래", .open), ("마음에 드는 문장 필사하고 싶어", .open), ("이 쪽에서 필사할 문장 하나 불러 줘", .ours), ("필사할 문장 골라 줘", .ours), ("좋은 문장 하나 필사해 보자", .ours),
                          ("이 문장 필사하자", .last), ("방금 읽은 문장 필사할래", .last), ("방금 문장 필사해 줘", .last), ("선행도 악행 못지않게, 이 문장 필사할래", .named("선행도 악행 못지않게"))] { check(CopySentence.start(text) == start, "whose sentence: \(text) \(String(describing: CopySentence.start(text)))") }
    for text in ["골라 줘", "네가 골라 줘", "아무거나", "민자가 좋은 문장 골라 줘", "알아서 골라 줘"] { check(CopySentence.leavesIt(text), "the app picks: " + text) }
    for text in ["필사한 문장 보여 줘", "필사 노트 열어 줘", "내가 필사한 글 다시 볼래"] { check(CopySentence.asksForList(text) && !CopySentence.asks(text), text) }
    for text in ["필사한 까닭이 뭐야", "필사하자", "문장 보여 줘"] { check(!CopySentence.asksForList(text), "no list: " + text) }
    for text in ["다른 문장", "아니 다른 거로 할래", "이 문장 말고 다른 거"] { check(CopySentence.reply(text) == .other, text) }
    // Chosen by reading it aloud (user, 2027-01-02, with this very sentence)
    let wanted = "우리는 여기서 선행도 악행 못지않게 사람들의 미움을 살 수 있다는 점을 유의해야 합니다."
    let pages = CopySentence.pages([(numbers: [142, 143], text: "— 142쪽 —\n\n[미움에 대하여]\n\n인간은 두려움을 불러일으키는 자보다 사랑을 베푸는 자를 해칠 때에 덜 주저합니다. 왜 그럴까요?\n\n— 143쪽 —\n\n군주는 미움을 피해야 합니다. 그가 [?]을 잃었다."),
                                    (numbers: [144], text: "황제들은 병사를 만족시키려 애썼습니다. \(wanted) 그래서 군주는 나라를 지키려고 때로 선하지 않아야 합니다.")])
    check(pages.map(\.number) == [142, 143, 144] && pages.map(\.sentences.count) == [2, 1, 3] && Set(pages.map(\.id)).count == 3, "pages by their numbers, no heading, no sentence with a hole: \(pages.map(\.sentences.count))")
    for heard in [wanted, "우리는 여기서 선행도", "우리는 여기서 성행도 악행 못지 않게 사람들의 미움을 살 수 있다는 점을 유의해야 합니다", "선행도 악행 못지않게", "우리는 여기서 선행도 이 문장으로 할래", "민자야 우리는 여기서 선행도 악행 못지않게"] {
        check(CopySentence.find(heard, in: pages).map { $0.sentence == wanted && $0.page == 144 } == true, "found as printed: \(heard) \(String(describing: CopySentence.find(heard, in: pages)?.cost))")
    }
    check(CopySentence.find("황제들은 병사를 만족시키려 애썼습니다 " + wanted, in: pages)?.sentence == wanted, "two sentences read: the longer one")
    check(CopySentence.find("사랑을 베푸는 자를 해칠 때에", in: pages)?.page == 142, "on a page before, from its middle")
    for heard in ["오늘 저녁에 뭐 먹을까", "음", "그래서", "내일 아침에 회의가 있어요", "비가 올 것 같아서 우산을 가져왔어요"] { check(CopySentence.find(heard, in: pages) == nil, "not in the book: \(heard) \(String(describing: CopySentence.find(heard, in: pages)))") }
    func answer(_ text: String) -> CopySentence.Answer { CopySentence.answer(text, in: pages, isCommand: ReadingPlanner.isCommand, isQuestion: ReadingTalk.wantsAnswer) }
    func isSentence(_ text: String) -> Bool { if case .sentence = answer(text) { return true } else { return false } }
    check(isSentence(wanted) && isSentence("인간은 두려움을 불러일으키는 자보다") && answer("골라 줘") == .ours && answer("그만할래") == .stop && answer("독서종료") == .command && answer("선행이 무슨 뜻이야") == .question && answer("오늘 저녁은 김치찌개로") == .unknown, "every answer to “어떤 문장을 쓸까요?”")
    check(answer("인간은 두려움을 불러일으키는 자보다가 무슨 뜻이야") == .question, "a question about a sentence is answered, not dictated")
    let first = CopiedSentence(text: wanted, page: 144, book: "군주론", at: start), again = CopiedSentence.adding(CopiedSentence(text: wanted, page: nil, book: nil, at: start + 60), to: [CopiedSentence(text: "다른 문장이다.", page: 3, book: nil, at: start), first])
    check(again.count == 2 && again[0].text == wanted && again[0].source == "군주론 · 144쪽" && again[0].at == start + 60 && again[1].source == "3쪽", "copied again: once, on top, with what is known")
    for (text, reply) in [("다음", CopySentence.Reply.next), ("다 썼어", .next), ("응 다음", .next), ("다시", .again), ("한 번 더 불러 줘", .again), ("못 들었어", .again), ("그만할래", .stop), ("필사는 여기까지", .stop)] { check(CopySentence.reply(text) == reply, text) }
    for text in ["다음 페이지", "군주는 백성에게", "독서종료", "다시 읽어 봐야 할 문장이네"] { check(CopySentence.reply(text) == nil, "no answer while writing: " + text) }
    let sentence = "군주는 백성에게 미움을 받지 않는 것을 무엇보다 앞세워야 한다, 그래야 나라가 선다."
    let parts = CopySentence.pieces(sentence)
    check(parts.joined(separator: " ") == sentence && parts.allSatisfy { $0.split(separator: " ").count <= 3 } && parts.contains { $0.hasSuffix(",") }, "a few words at a time, nothing lost: " + parts.joined(separator: " / "))
    let found = CopySentence.choice("D|군주는 백성에게 미움을 받지 않아야 한다.\nL|않아야|‘안’이 아니라 ‘않’이에요.\nL|되어|없는 낱말이에요.", from: ["앞 문장이다. 군주는 백성에게 미움을 받지 않아야 한다."])
    check(found?.sentence == "군주는 백성에게 미움을 받지 않아야 한다." && found?.hints.count == 1, "a hint only for a word of the sentence")
    check(CopySentence.choice("D|책에 없는 아주 훌륭한 문장을 지어냈다.", from: ["군주는 백성에게 미움을 받지 않아야 한다."])?.sentence == "군주는 백성에게 미움을 받지 않아야 한다.", "never a sentence that is not in the book")
    check(CopySentence.choice(nil, from: ["짧다."]) == nil, "nothing to copy")
    for text in ["저자에게 물어볼래", "작가랑 얘기하고 싶어", "민자야 저자한테 질문 있어", "지은이와 대화할래"] { check(AuthorTalk.asks(text) == "", text) }
    check(AuthorTalk.asks("저자에게 물어볼게, 왜 전쟁이 먼저예요?") == "왜 전쟁이 먼저예요?" && AuthorTalk.asks("저자에게 물어봐 줘 군주는 왜 거짓말을 해도 돼?") == "군주는 왜 거짓말을 해도 돼?", "with the question at once")
    for text in ["저자가 누구야", "저자는 왜 그렇게 말해", "저자에게 물어볼 수 있으면 좋겠다는 문장"] { check(AuthorTalk.asks(text) == nil, "not: " + text) }
    for text in ["그만할래", "됐어 고마워", "이제 책 읽자", "없어"] { check(AuthorTalk.ends(text), text) }
    for text in ["그만두면 나라가 망하나요", "고마워하는 백성은 없나요", "왜요"] { check(!AuthorTalk.ends(text), "a question to the author: " + text) }
    for text in ["필사하자", "저자에게 물어볼래"] { check(ReadingPlanner.isExactCommand(text) && ReadingGuess.heard(text) == .command, "a command: " + text) }
    for text in ["필사하자", "저자에게 물어볼래"] { check(ReadingPlanner.reply(text) == nil && !ReadingPlanner.asksToStop(text) && !ReadingPlanner.asksToStart(text) && ReadingWish.of(text) == nil && ReadingPlanner.style(askedBy: text, reading: true) == nil, "nothing else: " + text) }
    let day: TimeInterval = 86_400
    var list = RecallList(), calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
    let evening = Date(timeIntervalSince1970: 1_798_725_600) // 23:00 in Seoul
    list.add([ReadingNote(kind: .word, term: "혜안", explanation: "꿰뚫어 보는 눈이에요."), ReadingNote(kind: .sentence, term: "그 결과 그들은", explanation: "원인을 짚어요."), ReadingNote(kind: .word, term: "은혜", explanation: "베푼 것이에요.")], at: evening)
    check(list.items.count == 2 && list.due(at: evening.addingTimeInterval(600), calendar: calendar) == nil, "one sentence and one word, not on the same day")
    let morning = evening.addingTimeInterval(9 * 3600)
    let item = list.due(at: morning, calendar: calendar)
    check(item?.term == "그 결과 그들은" && RecallList.question(item!, at: morning, calendar: calendar).contains("어제 읽은"), "read in the evening, asked the next morning")
    list.wasAsked(item!, at: morning)
    check(list.due(at: morning, calendar: calendar)?.term == "은혜", "then the other one")
    list.wasAsked(list.due(at: morning, calendar: calendar)!, at: morning)
    check(RecallList.question(list.items[0], at: morning, calendar: calendar).contains("짧은 문장을 하나 만들어") || list.items[0].isSentence, "the second time the word is used")
    check(list.due(at: morning.addingTimeInterval(day), calendar: calendar) == nil && list.due(at: morning.addingTimeInterval(2 * day), calendar: calendar) != nil, "the second time after three days")
    for _ in 0..<3 { list.wasAsked(list.items[0], at: morning.addingTimeInterval(2 * day)) }
    var late = RecallList()
    late.add([ReadingNote(kind: .word, term: "궤휼", explanation: "속임수예요.")], at: evening)
    let weeks = evening.addingTimeInterval(20 * day)
    late.wasAsked(late.due(at: weeks, calendar: calendar)!, at: weeks)
    check(late.due(at: weeks, calendar: calendar) == nil && late.due(at: weeks.addingTimeInterval(2 * day), calendar: calendar) != nil, "after weeks without the book not all questions on one day")
    check(list.items.count == 1, "forgotten after the fourth time")
    var lost = RecallList()
    lost.add([ReadingNote(kind: .word, term: "궤휼", explanation: "속임수예요.")], at: evening)
    lost.wasAsked(lost.items[0], at: morning, lost: true)
    check(lost.items[0].asked == 0 && lost.due(at: morning, calendar: calendar) == nil && lost.due(at: morning.addingTimeInterval(day), calendar: calendar) != nil, "nothing came to mind: again the next day")
    lost.wasAsked(lost.items[0], at: morning.addingTimeInterval(day), lost: true)
    check(lost.items[0].asked == 1 && lost.due(at: morning.addingTimeInterval(2 * day), calendar: calendar) == nil, "but only once")
    lost.add([ReadingNote(kind: .word, term: "혜안", explanation: "꿰뚫어 보는 눈이에요."), ReadingNote(kind: .word, term: "은혜", explanation: "베푼 것이에요.")], at: morning.addingTimeInterval(20 * day))
    check(lost.due(at: morning.addingTimeInterval(22 * day), calendar: calendar)?.term == "궤휼", "what was begun is carried on")
    let old = #"[{"term":"궤휼","isSentence":false,"explanation":"속임수예요.","at":0,"asked":1}]"#
    check((try? JSONDecoder().decode(RecallList.self, from: Data("{\"items\":\(old)}".utf8)))?.items.count == 1, "the list of the earlier version is still read")
    check((try? JSONDecoder().decode(RecallList.self, from: JSONEncoder().encode(list))) == list, "kept")
    check(PageText.sentences("N|118|119\nBT|군주는⏎ 백성을‖\nT|살핀다.\nS|군주|뜻이에요.") == ["군주는 백성을", "살핀다."], "the text without the marks")
    check(MendFirst.question(ReadingNote(kind: .correction, term: "군주는", explanation: "", printed: "군주는 백성이 사랑받는다.", corrected: ""), placed: true).hasPrefix("책에는 “군주는 백성이 사랑받는다.”"), "the broken sentence is named")
}

print("The listening is to end (user, 2027-01-02)")
for text in ["듣기 종료", "듣기 종료해 줘", "그만 들어", "이제 그만 들어도 돼", "마이크 꺼 줘", "듣기 끝", "듣기 종류", "민자야, 듣기 종료", "독서 종료"] {
    for outLoud in [false, true] {
        if case .command(let words)? = heard(text, outLoud: outLoud, close: false) { check(ReadingWish.asksToStopHearing(words) || ReadingPlanner.asksToStop(words), text) } else { check(false, text) }
    }
}
for text in ["듣기 시작", "그만 들었다", "듣기 싫은 말", "그 말을 그만 들어야 했다", "다시 듣기", "마이크가 뭐야"] { check(!ReadingWish.asksToStopHearing(text), "goes on: \(text)") }

print("Every stage of a reading on every device")
do {
    /// As in the app: the device decides with the stage whether the name is needed
    func outcome(_ text: String, _ stage: ReadingEar.Stage, onEars: Bool, quietFor: TimeInterval) -> ReadingTalk.Wish? {
        let ear = ReadingEar(stage: stage, isOnEars: onEars, quietFor: quietFor)
        var talk = ReadingTalk()
        return talk.heard(text, at: start, own: book, outLoud: ear.needsName, close: ear.takesQuestions, names: CallNames(), isCommand: ReadingPlanner.isCommand)
    }
    let devices: [(String, Bool)] = [
        ("earphones, music sound", ListeningPlanner.isOnEars(.musicLink, name: "Galaxy Buds2", isGlasses: false)),
        ("earphones of unknown name", ListeningPlanner.isOnEars(.musicLink, name: "A3 Air", isGlasses: false)),
        ("earphones with a cable", ListeningPlanner.isOnEars(.cable, name: "Headphones", isGlasses: false)),
        ("glasses, music sound", ListeningPlanner.isOnEars(.musicLink, name: "My Glasses", isGlasses: true)),
        ("glasses, voice link", ListeningPlanner.isOnEars(.voiceLink, name: "My Glasses", isGlasses: true)),
        ("iPhone", ListeningPlanner.isOnEars(.iPhone, name: "Speaker", isGlasses: false)),
        ("speaker", ListeningPlanner.isOnEars(.musicLink, name: "JBL Flip", isGlasses: false)),
        ("car", ListeningPlanner.isOnEars(.musicLink, name: "KIA MOTORS", isGlasses: false)),
    ]
    check(devices.map(\.1) == [true, true, true, true, true, false, false, false], "what is on the ears")
    let always = ["듣기 종료", "그만 들어", "독서 종료", "멈춰", "민자야", "민자야, 독서 종료", "민자야, 이 문장 무슨 뜻이야", "잠깐만"]
    let commands = ["다시 읽어 줘", "계속 읽어 줘", "설명해 줘", "조금 천천히 읽어 줘", "페이지 분석해 줘", "사진 다시 찍어 줄래", "책장 방금 넘겼어"]
    let questions = ["이 문장 무슨 뜻이야", "주저가 뭐야", "쉽게 설명해 줘"]
    for (device, onEars) in devices {
        for stage in ReadingEar.Stage.allCases {
            let quiet: TimeInterval = stage == .speaking ? 0 : 20
            let free = onEars || stage != .speaking
            let dead = always.filter { outcome($0, stage, onEars: onEars, quietFor: quiet) == nil } + (commands + questions).filter { (outcome($0, stage, onEars: onEars, quietFor: quiet) != nil) != free }
            check(dead.isEmpty, "\(device), \(stage)\(dead.isEmpty ? "" : ": " + dead.joined(separator: ", "))")
        }
        // The user's own case: the page is over, nobody has spoken for a while, and then a word
        for quiet in [10.0, 60, 240, 3000] {
            let dead = (always + commands).filter { outcome($0, .waiting, onEars: onEars, quietFor: quiet) == nil } + questions.filter { (outcome($0, .waiting, onEars: onEars, quietFor: quiet) != nil) != (quiet < 300) }
            check(dead.isEmpty, "\(device), page over for \(Int(quiet)) s\(dead.isEmpty ? "" : ": " + dead.joined(separator: ", "))")
        }
    }
    check(outcome("인간은 두려움을 불러일으키는 자보다", .waiting, onEars: false, quietFor: 2) == nil, "the end of the book out of the loudspeaker is nobody's word")
}

print("Heard, and nothing understood: that is shown")
func missed(_ text: String, outLoud: Bool = false) -> String? {
    var talk = ReadingTalk()
    _ = talk.heard(text, at: start, own: book, outLoud: outLoud, close: false, names: CallNames(), isCommand: ReadingPlanner.isCommand)
    return talk.missed
}
check(missed("저녁 언제 먹어") == "저녁 언제 먹어" && missed("조금 이따 하자") != nil, "the words are kept for the screen")
check(missed("독서종료") == nil && missed("네") == nil && missed("사랑을 베푸는 자를 해칠 때에", outLoud: true) == nil, "not what was done, a single sound or the book itself")

print("What the line on top says about the microphone")
let signs: [Hearing] = [.off, .starting, .command, .meeting, .translation, .resting, .reading(needsName: true), .reading(needsName: false), .wakeWord, .answersOnly, .deaf]
check(Hearing.off.korean(name: "민자") == "지금은 안 들어요 · 눌러서 말하기", "switched off: said so, and what a tap does")
check(signs.filter { !$0.isOn } == [.off, .starting, .resting, .answersOnly, .deaf], "on only when sound arrives")
check(signs.allSatisfy { $0.korean(name: "민자").contains("듣고 있어요") == ($0.isOn && $0 != .wakeWord) }, "never claims to listen with the microphone off")
check(Hearing.reading(needsName: true).korean(name: "민자").contains("민자"), "through a loudspeaker the name comes first")

print("Second look, 2027-01-02")
for text in ["볼륨 좀 줄여 줘", "소리 좀 올려 줘", "말소리 좀 높여 줘", "설명 수준 올려 줘", "설명 좀 줄여 줘", "설명 난이도 낮춰 줘"] { check(ReadingWish.of(text) != .slower && ReadingWish.of(text) != .faster && ReadingWish.of(text) != .explainSlower && ReadingWish.of(text) != .explainFaster, "not the speed: " + text) }
check(ReadingWish.of("속도 좀 줄여 줘") == .slower && ReadingWish.of("속도를 높여 봐") == .faster, "the speed by name")
for text in ["안 넘겼어", "아직 안 넘겼어", "못 넘겼어요"] { check(ReadingPlanner.readsAgain(text) == nil && !ReadingPlanner.saysTurned(text) && !ReadingPlanner.asksToPhotograph(text) && ReadingWish.of(text) == .pause, text) }
check(ReadingPlanner.readsAgain("아니 넘겼어") == false && ReadingPlanner.saysTurned("방금 넘겼어"), "turned all the same")
for text in ["독서 시작해 주세요", "독서 시작합시다", "책 읽어 주세요", "책 읽어 주시겠어요"] { check(ReadingPlanner.asksToStart(text), text) }
for text in ["독서 종료해 주세요", "독서 그만해 주세요", "독서 끝내 주세요"] { check(ReadingPlanner.asksToStop(text), text) }
check(ReadingPlanner.asksToGoOn("계속 읽어 주세요") && ReadingPlanner.asksToPhotograph("다시 찍어 주세요") && ReadingPlanner.asksToShowPicture("찍은 사진 보여 주세요") && ReadingPlanner.saysCollected("다 찍었습니다"), "polite")
check(ReadingPlanner.level(askedBy: "대학생 수준으로 설명해 주세요") == .university, "polite level")
check(ReadingPlanner.level(askedBy: "초등학생 수준으로 설명해 줘", reading: false) == nil && ReadingPlanner.level(askedBy: "설명 수준 고1로 바꿔 줘", reading: false) == .high1 && ReadingPlanner.level(askedBy: "초등학생 수준으로 설명해 줘") == .elementary, "the level outside a reading only by name")
for (text, reply) in [("그럼요", ReadingPlanner.Reply.yes), ("물론이지", .yes), ("당연하지", .yes), ("네 부탁해요", .yes), ("아뇨 괜찮아요", .no), ("아니 됐어", .no), ("아니 잠깐만", .wait), ("네", .yes), ("아니요", .no)] { check(ReadingPlanner.reply(text) == reply, text) }
for text in ["멈춰", "정지", "일시정지"] { check(ReadingPlanner.goesOn(text) == false, "never goes on after " + text) }
for text in ["설명해 줘", "필사하자", "필사할래", "페이지 사진"] { check(ReadingPlanner.isCommand(text), "short, and a command: " + text) }
for (text, rate) in [("1.25배로 읽어 줘", 130), ("1.2배로 읽어 줘", 120), ("10배로 읽어 줘", 200), ("두 배 빠르게 읽어 줘", 200), ("일 점 오배로 읽어 줘", 150), ("0.8배속으로", 80)] { check(ReadingPlanner.speed(askedBy: text, reading: true) == .set(ReadingSpeed(rawValue: rate)!) || rate == 130 && ReadingPlanner.speed(askedBy: text, reading: true) == .set(ReadingSpeed(rawValue: 120)!), text) }
check(ReadingSpeed.least.changed(by: .muchSlower) == nil && ReadingSpeed(rawValue: 60)!.changed(by: .muchSlower) == .least && ReadingSpeed.normal.changed(by: .muchSlower) == .slowest && ReadingSpeed.most.changed(by: .set(.most)) == nil && ReadingPlanner.speed(askedBy: "제일 빨리 읽어 줘", reading: true) == .set(.most), "never faster when slower was asked for")
check(ReadingWish.explainDelay.command(value: "삼십") == nil && ReadingWish.explainDelay.command() != nil && ReadingWish.explainDelay.command(value: "10") != nil, "a value that is no number")

// The reader gets better (`ReadingGrowth.swift`)
do {
    for text in ["뭐라고?", "다시 말해 줘", "못 들었어", "질문이 뭐였지", "한 번 더", "질문 다시 말해 줘"] { check(AnswerPause.of(text) == .again, "said once more: " + text) }
    for text in ["잠깐만", "음", "음 글쎄", "생각 중이야", "조금만 기다려 줘", "네", "어디 보자", "생각 좀 해 볼게"] { check(AnswerPause.of(text) == .thinking, "still thinking: " + text) }
    for text in ["몰라", "끝", "전쟁 이야기", "음 전쟁 이야기", "글쎄 잘 모르겠어", "다시 일어선 로마", "그만", "네가 설명해 줘", "생각이 안 나"] { check(AnswerPause.of(text) == nil, "an answer: " + text) }
    for text in ["묻지 마", "그만 물어봐", "이제 안 물어봐도 돼", "끝날 때 묻지 마"] { check(ReadingGrowth.isRefused(here: text), "not any more: " + text) }
    for text in ["누구도 묻지 않았다는 것", "백성에게 물어봐야 한다는 말"] { check(!ReadingGrowth.isRefused(here: text), "an answer: " + text) }
    check(ReadingGuess.heard("기억이 안 나") == .explain && ReadingGuess.knewNothing("기억이 안 나") && !ReadingGuess.knewNothing("넘어가") && !ReadingGuess.knewNothing("그냥 설명해 줘"), "passing is not failing")
    check(ReadingGuess.heard("멈춰") == .command && ClosingRecall.isOver("멈춰") && ClosingRecall.isOver("마이크 꺼 줘"), "a stop is no thought")
    for text in ["나 얼마나 늘었어?", "독서 실력 얼마나 늘었는지 알려 줘", "내 성장 보여 줘", "문해력이 얼마나 늘었어요", "민자야 내 독서 성장 기록 알려 줘"] {
        check(GrowthLog.asks(text) && ReadingPlanner.isExactCommand(text), "how much: " + text)
    }
    for text in ["로마가 얼마나 늘었어", "병력이 얼마나 늘었어", "그의 성장을 알려 줘", "성장이 뭐야", "경제 성장 기록 알려 줘"] { check(!GrowthLog.asks(text), "about the book: " + text) }
    for text in ["끝날 때 묻지 마", "이제 마칠 때 물어보지 말아 줘", "독서 끝날 때 질문하지 마", "끝날 때마다 묻지 마"] { check(ReadingGrowth.isRefused(by: text), "not at the end: " + text) }
    for text in ["먼저 묻지 마", "끝날 때 알려 줘", "전쟁이 끝날 때 왜 묻지"] { check(!ReadingGrowth.isRefused(by: text), "something else: " + text) }
    for text in ["끝", "그냥 끝내 줘", "됐어", "몰라", "생각 안 나", "오늘은 그만할래", "나중에 할게", "독서종료", "아니 괜찮아"] { check(ClosingRecall.isOver(text), "over: " + text) }
    for text in ["한니발이 알프스를 넘은 이야기", "전쟁이 끝났다는 것", "군주는 미움을 받지 말라는 말이 남았어", "기억나는 건 운명 이야기야", "그만큼 신하가 중요하다는 얘기"] {
        check(!ClosingRecall.isOver(text) && !ReadingPlanner.isExactCommand(text), "what has stayed: " + text)
    }
    check(GrowthMark.of("R|맞아요.\nK|held") == .held && GrowthMark.of("R|맞아요.\n K| Open ") == .open && GrowthMark.of("R|맞아요.") == nil && GrowthMark.of("K|great") == nil, "the mark")
    check(ReadingGuess.reply("R|맞아요.\nK|held") == .said("맞아요."), "the mark is not spoken")
    check(ReadingGrowth.deep.guess(chosen: .off) == .once && ReadingGrowth.deep.guess(chosen: .twice) == .twice && ReadingGrowth.light.guess(chosen: .off) == .off, "deep asks on every page")

    let now = Date(timeIntervalSince1970: 1_798_725_600)
    var log = GrowthLog()
    check(log.depth == .meaning && log.told().contains("아직"), "nothing yet")
    func add(_ marks: [GrowthMark], _ depth: GrowthDepth) { for mark in marks { log.add(.guess, mark, depth: depth, at: now) } }
    add([.held, .open, .held], .meaning)
    check(log.depth == .meaning, "three are too few")
    add([.held], .meaning)
    check(log.depth == .reason, "three of four: asked for the reason")
    add([.partly, .open, .open], .reason)
    check(log.depth == .meaning, "twice nothing: back to the meaning")
    add([.held, .held, .held, .held], .meaning); add([.held, .held, .partly, .held], .reason)
    check(log.depth == .objection, "then what an opponent would say")
    add([.held, .held, .held, .held], .objection)
    check(log.depth == .objection, "the last one")
    log.add(.guess, .held, at: now)
    check(log.depth == .objection, "a word changes nothing")
    log.add(.closing, .partly, at: now); log.add(.recall, .open, at: now)
    check(log.told().contains("1개 가운데 0개") && !log.told().contains("니다") && !log.told().contains("견주면"), "figures as they are: \(log.told())")
    var long = GrowthLog()
    for index in 0..<20 { long.add(.guess, index < 10 ? .open : .held, depth: .meaning, at: now) }
    check(long.told().contains("처음 10곳에서는 0곳, 최근 10곳에서는 10곳"), "then and now: \(long.told())")
    check((try? JSONDecoder().decode(GrowthLog.self, from: JSONEncoder().encode(log))) == log, "kept")
    let note = ReadingNote(kind: .sentence, term: "그 결과 그들은", explanation: "원인을 짚어요.")
    check(ReadingGuess.question(note, placed: true, first: false, depth: .objection).contains("반대하는 사람") && ReadingGuess.question(ReadingNote(kind: .word, term: "혜안", explanation: ""), placed: true, first: false, depth: .objection) == "어떤 뜻일 것 같으세요?", "only a sentence is asked deeper")
    check(ClosingRecall.request("운명", text: String(repeating: "가", count: 9000)).contains("beginning is missing") && !ClosingRecall.request("운명", text: "가").contains("missing"), "a long reading is cut, and that is said")
}

print(failures == 0 ? "All talk checks passed" : "\(failures) talk checks FAILED")
exit(failures == 0 ? 0 : 1)
