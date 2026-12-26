import Foundation

// Checks for the app hearing its own voice: the real app code (OwnVoice.swift), run before every build.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

let movie = "신병 더 무비: 군병원에 귀신이 산다는 12월 30일에 개봉할 예정이에요. 신병 시리즈의 첫 극장판이고, 군병원에서 벌어지는 공포 코미디예요. 평점이나 흥행 순위는 확인하지 못했어요."
let movieRead = "신병 더 무비: 군병원에 귀신이 산다는 십이월 삼십일에 개봉할 예정이에요."

func verdict(_ heard: String, outLoud: Bool, said: [String] = [movie, movieRead]) -> OwnVoice.Verdict {
    var voice = OwnVoice()
    voice.say(said)
    return voice.verdict(on: heard, outLoud: outLoud)
}

do {
    print("The app answered itself (user, 2026-12-26, loudspeaker of the iPhone)")
    let misheard = ["군병원의 예정에", "신병 더 무비 군병원의 귀신이 산다는 12월 30일에 개봉할 예정에", "신병 더 무비 군병원의 귀신이 산다는 십이월 삼십일 개봉 할 예정에요"]
    for heard in misheard {
        check(verdict(heard, outLoud: true) == .ignore, "loudspeaker: \(heard)")
        check(verdict(heard, outLoud: false) == .ignore, "glasses: \(heard)")
    }
    // As the words arrive, one after the other
    let words = misheard[1].split(separator: " ").map(String.init)
    check(words.indices.allSatisfy { verdict(words[...$0].joined(separator: " "), outLoud: false) == .ignore }, "every beginning of it")
}

do {
    print("Loudspeaker: only a clear word stops the answer")
    for heard in ["전혀 다른 말이 들려요", "곰병원 내 귀 시니 상다 시비를", "오늘 날씨 어때"] {
        check(verdict(heard, outLoud: true) == .ignore, "not a question: \(heard)")
    }
    for heard in ["그만", "잠깐만", "신병 더 무비 곰병원의 귀시니 상다는 그만", "신병 더 무비 잠깐 귀신이"] {
        check(verdict(heard, outLoud: true) == .stop, "stops: \(heard)")
    }
    check(verdict("이제 그만", outLoud: true, said: ["이제 그만 보고 싶으면 말해 주세요."]) == .ignore, "the app says the stop word itself")
}

do {
    print("Glasses and earphones: the user may still speak into the answer")
    check(verdict("오늘 날씨 어때", outLoud: false) == .command("오늘 날씨 어때"), "another question")
    check(verdict("신병 더 무비 군병원의 집으로 안내해 줘", outLoud: false) == .command("집으로 안내해 줘"), "after misheard words only the user's")
    check(verdict("신병 더 무비 상영관 알려줘", outLoud: false) == .command("상영관 알려줘"), "about the same film")
    check(verdict("그만", outLoud: false) == .stop, "stop word")
    check(verdict("음", outLoud: false) == .ignore, "a sound")
    check(verdict("아이에스오 만사천일 인증은", outLoud: false, said: ["ISO 14001 인증은", "아이에스오 만 사천일 인증은"]) == .ignore, "read aloud differently")
}

do {
    print("The end of the answer right after it")
    let last = [movie, movie]
    func rest(_ heard: String, _ last: [String] = last) -> String { OwnVoice.withoutEnding(heard, last: last) }
    for heard in ["못했어요", "못했", "확인하지 못했어요", "하지 모했어요"] { check(rest(heard).isEmpty, "no question: \(heard)") }
    check(rest("못했어요 내일 날씨 어때") == "내일 날씨 어때", "the user's words stay")
    for heard in ["네", "응", "아니", "그만", "집으로 가자", "군병원에 귀신이 산다 예매해 줘", "평점 알려 줘", "내일 일정 알려 줘"] {
        check(rest(heard) == heard, "stays: \(heard)")
    }
    check(rest("맞아요", ["이 주소가 맞아요?"]) == "맞아요", "answer to a question")
    check(rest("회사로 가자", ["집으로 갈까요, 회사로 갈까요?"]) == "회사로 가자", "one of two offered")
    check(rest("종료", ["대화를 종료할까요?"]) == "종료", "종료 after the question")
}

do {
    print("Speed")
    var voice = OwnVoice()
    voice.say([String(repeating: movie, count: 10)])
    let heard = String(repeating: movie + " 곰병원 ", count: 5)
    let start = Date()
    for _ in 0..<10 { _ = voice.verdict(on: heard, outLoud: false) }
    let took = Date().timeIntervalSince(start)
    print("  10 results of a long answer: \(took) s")
    check(took < 3, "fast enough for every new word (this build is not optimized)")
}

print(failures == 0 ? "All own voice checks passed" : "\(failures) own voice checks FAILED")
exit(failures == 0 ? 0 : 1)
