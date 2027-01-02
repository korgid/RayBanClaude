import Foundation

// Checks for the stories of a walk: the real app code (WalkStory.swift, WalkStories.swift), run before every build.

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}
func wish(_ wanted: WalkWish?, tells: Bool, _ texts: String...) {
    texts.forEach { let got = WalkWish.of($0, tells: tells); check(got == wanted, "\(tells ? "telling" : "before"): \($0)" + (got == wanted ? "" : " -> \(String(describing: got))")) }
}

// The stories themselves
let all = WalkStory.all
check(all.count >= 11, "stories: \(all.count)")
check(Set(all.map(\.id)).count == all.count, "every id once")
for story in all {
    check(story.lines.count > 20 && (150...300).contains(story.seconds), "\(story.title): \(story.lines.count) lines, \(Int(story.seconds)) s")
    check(!story.source.isEmpty && !story.title.hasSuffix("."), "  source, title")
    let odd = story.lines.filter { line in
        line.text.contains("/") || line.text.contains(":") || line.text.contains("니다") || line.text.contains { $0.isASCII && ($0.isNumber || $0.isLetter) }
            || !(0.3...3).contains(line.rest) || line.text.count > 130 || !".?!".contains(line.text.last ?? " ")
            || line.text.range(of: "(^|\\s)(그는|그가|그의|그를|그에게|그녀)", options: .regularExpression) != nil // the user confuses pronouns
    }
    check(odd.isEmpty, "  clean lines \(odd.map(\.text))")
}
check(all.contains { Set($0.lines.map { "\($0.speaker)" }).count == 3 }, "three voices")

// How many fit
for minutes in [3, 5, 10, 15, 20, 30] {
    let told = WalkTelling(minutes: minutes, stories: WalkStory.chosen(for: minutes, heard: []))
    let seconds = told.steps.reduce(0) { $0 + $1.line.seconds }
    check(abs(seconds - Double(minutes * 60)) < 130, "\(minutes) min: \(told.stories.count) stories, \(Int(seconds)) s")
}
check(WalkStory.chosen(for: 60, heard: []).count == all.count, "an hour: all of them")
check(WalkTelling(minutes: 60, stories: all).steps[0].line.text.contains("다 모으면"), "an hour: says that it is shorter")
let heard = all.dropLast().map(\.id)
check(WalkStory.chosen(for: 5, heard: heard).first == all.last, "a new one first")
check(WalkStory.chosen(for: 5, heard: WalkStory.heard(all[0].id, in: all.map(\.id))).first == all[1], "all heard: the one heard longest ago")

// Going through it
var telling = WalkTelling(minutes: 10, stories: WalkStory.chosen(for: 10, heard: []))
var (ended, lines): ([String], [String]) = ([], [])
while let step = telling.step {
    lines.append(step.line.text)
    if let story = telling.advance() { ended.append(story.id) }
}
check(ended == telling.stories.map(\.id) && telling.isOver, "every story counts as heard at its end")
check(lines.filter { $0.contains("절반쯤") }.count == 1, "the half, once")
check(telling.advance() == nil && !telling.next(), "nothing behind the end")
telling = WalkTelling(minutes: 10, stories: Array(all.prefix(3)))
for _ in 0..<10 { _ = telling.advance() }
telling.again()
check(telling.step?.line.text.hasSuffix(all[0].title + ".") == true, "again: from the title")
check(telling.next() && telling.number == 2, "next: the second")
telling.back()
check(telling.number == 1, "back right after the beginning: the one before")
check(telling.next() && telling.next() && !telling.next() && telling.number == 3, "the last one")
check(WalkTelling(minutes: 5, stories: [all[0]]).steps.allSatisfy { !$0.line.text.contains("절반쯤") }, "a short walk: no turning")
check(WalkTelling(minutes: 10, stories: []).steps.count == 2, "no story: no crash")

// Words
wish(.start(minutes: nil), tells: false, "산책 이야기 들려줘", "산책 이야기 들려 줄래?", "산책할 때 들을 이야기 틀어 줘", "산책하면서 들을 얘기 하나 해 줘", "산책 이야기", "걸으면서 들을 이야기 들려줘",
     "산책할 건데 이야기 한 편 들려주세요", "이야기 들려줘 산책하게")
wish(.start(minutes: 10), tells: false, "산책 이야기 10분 들려줘", "십 분짜리 산책 이야기 들려줘", "산책 이야기 십분만")
wish(.start(minutes: 25), tells: false, "이십오 분 산책 이야기 들려줘")
wish(.start(minutes: 60), tells: false, "한 시간 산책할 건데 이야기 들려줘")
wish(.start(minutes: 20), tells: true, "산책 이야기 20분짜리로 들려줘")
wish(nil, tells: false, "산책 가자", "산책 이야기가 뭐야", "산책하기 좋은 곳 추천해 줘", "이야기 들려줘", "그만", "다음 이야기", "멈춰", "산책 이야기 말고 날씨 알려 줘", "산책 나가도 될까", "오늘 산책하기 좋은 날씨야?",
     "회의 이야기 정리해 줘", "집으로 안내해 줘")
wish(.stop, tells: true, "그만", "이야기 그만", "이제 그만 들을래", "이야기 끝내 줘", "종료", "그만해 줘", "꺼 줘", "산책 이야기 종료해 줘", "이제 됐어", "그만할게요")
wish(.hold, tells: true, "멈춰", "잠깐만", "잠깐 멈춰 줘", "일시정지", "잠시만 기다려")
wish(.goOn, tells: true, "이어서 들려줘", "계속", "계속해 줘", "이어서", "이야기 계속 들려줘")
wish(.next, tells: true, "다음 이야기", "다른 이야기 들려줘", "다음 거", "넘어가", "다음으로 넘어가 줘", "다른 걸로 바꿔 줘".replacingOccurrences(of: "걸", with: "거"))
wish(.again, tells: true, "다시 들려줘", "처음부터 다시", "처음부터 들려줘", "못 들었어")
wish(nil, tells: true, "한니발이 누구야", "지금 몇 시야", "다음 일정 알려 줘", "집으로 안내해 줘", "오늘 날씨 어때", "계속 비가 올까", "다음 주 날씨", "그만두는 게 좋을까", "다시 비가 와?", "끝나는 시간이 언제야")
check(WalkWish.of("산책 이야기 그만", tells: false) == .stop, "stop by its name")

func answer(_ text: String, _ wanted: WalkWish.Answer?) { let got = WalkWish.answer(text); check(got == wanted, "answer: \(text)" + (got == wanted ? "" : " -> \(String(describing: got))")) }
answer("십 분", .minutes(10)); answer("10분이요", .minutes(10)); answer("이십 분 정도", .minutes(20)); answer("오분", .minutes(5)); answer("삼십분", .minutes(30)); answer("20", .minutes(20)); answer("십", .minutes(10))
answer("아무거나", .minutes(10)); answer("짧게", .minutes(5)); answer("길게 들려줘", .minutes(20)); answer("네", .minutes(10)); answer("반 시간", .minutes(30)); answer("두 분", nil)
answer("아니 됐어", .no); answer("취소", .no); answer("집으로 안내해 줘", nil); answer("오늘 날씨 어때", nil); answer("1분", .minutes(3)); answer("백 분", nil)
answer("30분 뒤에 깨워 줘", nil); answer("이분이 누구야", nil); answer("길 안내해 줘", nil); answer("제일 긴 걸로", .minutes(20)); answer("십오 분 걸을 거야", .minutes(15)); answer("10분 전에 알려 줘", nil); answer("잠깐만", nil); answer("잠깐 걸을 거야", .minutes(5)); answer("잘 모르겠어", .minutes(10))
wish(.start(minutes: nil), tells: false, "산책길에 들을 이야기 들려줘")
wish(nil, tells: false, "산책하기 좋은 곳 이야기해 줘", "오늘 산책 날씨 이야기해 줘", "산책 코스 이야기해 줘")

print(failures == 0 ? "All walk story checks passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
