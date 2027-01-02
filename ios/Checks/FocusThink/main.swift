import Foundation

// "집중 시작" and "생각 훈련": what is understood, how the time is counted, and what comes next

var failed = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { failed += 1 }
    print(ok ? "  ok   \(what)" : "  FAIL \(what)")
}
func same<T: Equatable>(_ got: T, _ wanted: T, _ what: String) { check(got == wanted, got == wanted ? what : "\(what): \(got), wanted \(wanted)") }

print("Starting to concentrate")
for (text, minutes) in [("집중 시작", nil), ("집중할게", nil), ("집중 시간", nil), ("민자야, 집중 시작해 줘", nil), ("25분 집중할게", 25), ("집중 30분 시작해 줘", 30), ("한 시간 집중할래요", 60),
                        ("1시간 반 집중할게", 90), ("1시간 20분 동안 집중하자", 80), ("이십오 분 집중 시작", 25), ("삼십 분만 집중할게", 30), ("집중 모드 켜 줘", nil), ("반 시간 집중할게", 30), ("집중 시간 20분으로 시작", 20)] as [(String, Int?)] {
    same(FocusWish.of(text, runs: false), .start(minutes: minutes, goal: nil), text)
}
same(FocusWish.of("책 읽는 데 30분 집중할게", runs: false), .start(minutes: 30, goal: "책 읽기"), "goal and time in one sentence")
same(FocusWish.of("영어 단어 외우기 20분 집중할게", runs: false), .start(minutes: 20, goal: "영어 단어 외우기"), "a goal before the time")
for text in ["왜 집중이 안 될까", "집중력 높이는 방법 알려 줘", "집중이 뭐야", "집중 음악 틀어 줘", "요즘 집중이 잘 안 돼", "회사로 안내해 줘", "집중호우 언제 와", "집중 시간은 몇 분이 좋아", "30분 뒤에 알려 줘", "독서시작"] {
    same(FocusWish.of(text, runs: false), nil, "something else: \(text)")
}

print("While it runs")
for (text, wanted) in [("집중 끝", FocusWish.end), ("집중 종료해 줘", .end), ("집중 그만할래", .end), ("집중 잠깐 멈춰 줘", .pause), ("잠깐 집중 멈춰", .pause), ("집중 조금 쉴게", .pause),
                       ("집중 다시 시작", .goOn), ("다시 집중할게", .goOn), ("집중 이어서 하자", .goOn), ("집중 얼마나 남았어", .status), ("몇 분 남았어", .status),
                       ("우유 사기 나중에 할게", .park("우유 사기")), ("생각 맡길게, 메일 답장", .park("메일 답장")), ("엄마한테 전화하기 적어 둬", .park("엄마한테 전화하기")), ("세탁소는 이따가 생각할게", .park("세탁소"))] {
    same(FocusWish.of(text, runs: true), wanted, text)
}
same(FocusWish.of("몇 분 남았어", runs: false), nil, "nothing runs: not ours")
same(FocusWish.of("우유 사기 나중에 할게", runs: false), nil, "nothing runs: nothing is put down")
same(FocusWish.of("나중에 할게", runs: true), nil, "nothing to put down")
for text in ["끝", "그만", "집으로 안내해 줘", "이 문장 무슨 뜻이야", "이것 좀 기억해 줘", "조금 이따 하자"] { same(FocusWish.of(text, runs: true), nil, "does not end it: \(text)") }

print("The goal")
same(FocusTalk.goal("책 열 쪽 읽기"), .named("책 열 쪽 읽기", minutes: nil), "named")
same(FocusTalk.goal("책 열 쪽 읽기, 20분"), .named("책 열 쪽 읽기", minutes: 20), "with another time")
same(FocusTalk.goal("3분 요리 정리"), .named("3분 요리 정리", minutes: nil), "a number inside is no time")
same(FocusTalk.goal("그냥 시작해"), .open(minutes: nil), "none")
same(FocusTalk.goal("20분"), .open(minutes: 20), "only the time")
same(FocusTalk.goal("안 할래"), .cancelled, "not now")

print("The clock")
let start = Date(timeIntervalSince1970: 1_800_000_000)
func at(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }
var session = FocusSession(goal: "책", minutes: 20, startedAt: start)
same(session.phase(at: at(5)), .running(left: 900), "15 minutes left")
session.pause(at: at(5))
same(session.phase(at: at(15)), .paused, "stands still")
check(session.due(from: at(15)) == nil, "no notification meanwhile")
session.goOn(at: at(15))
same(session.due(from: at(15)), at(30), "the pause does not count")
same(session.phase(at: at(31)), .over, "the time is up")
var onTime = session
onTime.end(at: at(32))
same(onTime.minutesWorked, 22, "going on longer counts")
session.end(at: at(300))
same(session.minutesWorked, 20, "forgotten: only the chosen time")
var left = FocusSession(goal: "", minutes: 20, startedAt: start)
left.pause(at: at(7))
left.end(at: at(90))
same(left.minutesWorked, 7, "ended out of a pause")
check((try? JSONDecoder().decode(FocusSession.self, from: JSONEncoder().encode(left))) == left, "kept and read again")

print("How long the next time")
func log(_ all: [(Int, Double, FocusDrift?)]) -> FocusLog {
    var log = FocusLog()
    for (planned, worked, drift) in all {
        var one = FocusSession(goal: "", minutes: planned, startedAt: start)
        one.end(at: at(worked))
        log.add(one, drift: drift)
    }
    return log
}
same(log([]).next, 15, "the first")
same(log([(15, 15, FocusDrift.none)]).next, 15, "once is not enough")
same(log([(15, 15, FocusDrift.none), (15, 16, .few)]).next, 20, "twice held: longer")
same(log([(15, 15, FocusDrift.none), (15, 16, nil)]).next, 15, "not said how it went: unchanged")
same(log([(15, 15, .often), (15, 6, .few)]).next, 10, "twice not: shorter")
same(log([(15, 15, .few), (20, 20, .few)]).next, 20, "another length begins anew")
same(log([(60, 60, .few), (60, 60, .few)]).next, 60, "the longest")
same(log([(90, 90, .few), (90, 90, .few)]).next, 90, "a longer one of their own is not cut")
same(log([(5, 2, .often), (5, 2, .often)]).next, 5, "the shortest")
same(log([(3, 1, .often), (3, 1, .often)]).next, 3, "not longer after two that did not work")
same(log([(15, 0.5, .few)]).entries.count, 0, "less than a minute is none")
print("  " + log([(15, 15, .few), (15, 16, .few)]).told(log([(15, 16, .few)]).entries[0], parked: ["우유 사기", "메일 답장"]))
check(log([]).told(at: start) == nil, "nothing to tell yet")
print("  " + (log(Array(repeating: (15, 15, .few), count: 5) + Array(repeating: (25, 25, .few), count: 5)).told(at: at(60)) ?? ""))

print("How it went")
for (text, wanted) in [("거의 없었어", FocusDrift.none), ("전혀 안 났어요", .none), ("집중 잘 됐어", .none), ("가끔", .few), ("한두 번 났어", .few), ("자주 났어", .often), ("집중이 잘 안 됐어", .often), ("딴생각이 많았어", .often)] {
    same(FocusDrift.of(text), wanted, text)
}
check(FocusDrift.of("회사로 안내해 줘") == nil, "no answer")

print("Starting to think")
for text in ["생각 훈련 시작", "생각 훈련하자", "오늘의 생각 훈련", "생각할 거리 줘", "사고력 훈련 시작해 줘", "민자야 생각 키우기"] { same(ThinkWish.of(text), .start, text) }
same(ThinkWish.of("같이 생각해 보자"), .own(nil), "a question of their own")
same(ThinkWish.of("이사를 갈지 같이 생각해 보자"), .own("이사를 갈지"), "named at once")
for text in ["이 문장 어떻게 생각해", "생각이 안 나", "너는 어떻게 생각해", "생각보다 춥네", "나중에 생각할게", "훈련 일정 알려 줘", "비상대응 훈련 계획 알려 줘"] { same(ThinkWish.of(text), nil, "something else: \(text)") }

print("While thinking")
same(ThinkTalk.heard("그만할래", atStart: false), .stop, "stop")
same(ThinkTalk.heard("다른 질문 줘", atStart: true), .another, "another question")
same(ThinkTalk.heard("다른 것으로 바꿔 줘", atStart: false), .thought("다른 것으로 바꿔 줘"), "later it is a thought")
same(ThinkTalk.heard("뭐라고?", atStart: true), .again, "again")
same(ThinkTalk.heard("음 잠깐만", atStart: true), .wait, "thinking")
for text in ["모르겠어", "그만두는 게 낫다고 생각해", "끝까지 지켜야 한다고 봐", "다른 사람은 다를 수 있지"] { same(ThinkTalk.heard(text, atStart: true), .thought(text), "a thought: \(text)") }

print("Answers of the model")
same(ThinkTalk.reply("R|약속이 믿음을 만든다는 말이네요.\nQ|언제 그렇게 느끼셨어요?\nK|held"), .next(line: "약속이 믿음을 만든다는 말이네요.", question: "언제 그렇게 느끼셨어요?", mark: "held"), "next question")
same(ThinkTalk.reply("R|처음보다 좁아졌어요.\nP|상대가 모를 때는 어떨지요.\nK|great"), .closing(line: "처음보다 좁아졌어요. 더 생각해 볼 것도 하나 있어요. 상대가 모를 때는 어떨지요.", mark: nil), "the end")
same(ThinkTalk.reply("R|괜찮아요.\nQ|컵이라면 어떨까요?\nK|stay"), .next(line: "괜찮아요.", question: "컵이라면 어떨까요?", mark: ThinkTalk.stay), "the same once more")
same(ThinkTalk.reply("OTHER"), .other, "something else")
same(ThinkTalk.reply("CARE|많이 힘드셨겠어요."), .care("많이 힘드셨겠어요."), "care comes first")
check(ThinkTalk.reply("  ") == nil, "nothing")
same(ThinkTopic.question("Q|짧다"), nil, "too short for a question")

print("The book of thoughts")
func thought(_ days: Double, _ skill: ThinkSkill, mark: String = "held", area: String? = nil, again: UUID? = nil, whole: Bool = true) -> Thought {
    var one = Thought(at: start.addingTimeInterval(days * 86400), question: "물음 \(days)", area: area, skill: skill, again: again)
    one.turns = [.init(step: .opinion, asked: "a", said: "처음", mark: mark), .init(step: .skill, asked: "s", said: "가운데", mark: mark)] + (whole ? [.init(step: .final, asked: "f", said: "끝", mark: mark)] : [])
    return one
}
func day(_ days: Double) -> Date { start.addingTimeInterval(days * 86400) }
var book = ThoughtBook()
check(book.due(at: start) == nil && book.told == nil, "empty")
book.keep(Thought(at: start, question: "x", skill: .cause))
same(book.thoughts.count, 0, "nothing said, nothing kept")
let first = thought(0, .assumption)
book.keep(first)
book.keep(thought(1, .cause, whole: false))
check(book.due(at: day(6)) == nil, "not before a week")
same(book.due(at: day(7))?.id, first.id, "after a week")
check(book.due(at: day(40))?.id == first.id, "one that was not finished does not come back")
book.cameBack(first.id, at: day(7))
var second = thought(7, .otherEyes, again: first.id)
second.again = first.id
book.keep(second)
check(book.due(at: day(31)) == nil, "never twice in a row")
book.keep(thought(8, .consequence))
same(book.due(at: day(31))?.question, "물음 8.0", "the latest first")
same(book.nextSkill, .assumption, "each one twice, never the last one again")
book.keep(book.thoughts[0])
same(book.thoughts.count, 4, "kept once")
var many = ThoughtBook()
for skill in ThinkSkill.allCases + ThinkSkill.allCases { many.keep(thought(Double(many.thoughts.count), skill, mark: skill == .cause ? "open" : "held")) }
same(many.nextSkill, .cause, "then what succeeds least")
var areas = ThoughtBook(), seen: [String] = []
for step in 0..<12 { let area = areas.nextArea(); seen.append(area); areas.keep(thought(Double(step), .cause, area: area)) }
same(Set(seen).count, ThinkTopic.areas.count, "every area before one comes again")
same(ThinkStep.opinion.next(again: false), .reason, "first the reason")
same(ThinkStep.opinion.next(again: true), .skill, "met again: shorter")
check(ThinkTalk.short(String(repeating: "생각 ", count: 60)).count <= 91, "not the whole speech")
print("  " + (many.told ?? ""))
print("  " + ThinkTopic.again(first, at: day(7)))

precondition(failed == 0, "\(failed) checks failed")
print("All checks for concentrating and thinking passed")
