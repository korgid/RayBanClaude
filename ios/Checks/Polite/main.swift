import Foundation

// Checks for the tone: everything the app says ends in "~요". Run with the folder of the app's code as argument, the
// fixed sentences are looked through, too.

var failures = 0
func check(_ what: String, _ got: String, _ expected: String) {
    if got == expected { print("  ok   \(what)") } else { failures += 1; print("  FAIL \(what): \(got) – expected \(expected)") }
}

let sentences: [(String, String)] = [
    // Everyday endings
    ("내일은 비가 옵니다.", "내일은 비가 와요."), ("네, 가능합니다.", "네, 가능해요."), ("회의는 3시에 있습니다.", "회의는 3시에 있어요."),
    ("이미 보냈습니다!", "이미 보냈어요!"), ("일찍 갔습니다.", "일찍 갔어요."), ("확인하겠습니다", "확인하겠어요"), ("없습니다.", "없어요."),
    ("그렇게 하면 됩니다.", "그렇게 하면 돼요."), ("안내해 드립니다.", "안내해 드려요."), ("그렇지 않습니다.", "그렇지 않아요."),
    ("같습니다.", "같아요."), ("좋습니다.", "좋아요."), ("많습니다.", "많아요."), ("괜찮습니다.", "괜찮아요."), ("감사합니다.", "감사해요."),
    // Is
    ("오늘은 금요일입니다.", "오늘은 금요일이에요."), ("이것은 소화기입니다.", "이것은 소화기예요."), ("사실이 아닙니다.", "사실이 아니에요."),
    ("기준은 50ppm입니다.", "기준은 50ppm이에요."), ("길이는 5m입니다.", "길이는 5m예요."), ("무게는 20kg입니다.", "무게는 20kg이에요."),
    ("습도는 40%입니다.", "습도는 40%예요."), ("기온은 21℃입니다.", "기온은 21℃예요."), ("답은 7입니다.", "답은 7이에요."), ("답은 4입니다.", "답은 4예요."),
    ("이 문서는 MSDS입니다.", "이 문서는 MSDS예요."), ("산업안전보건법(산안법)입니다.", "산업안전보건법(산안법)이에요."),
    ("비가 올 겁니다.", "비가 올 거예요."), ("비가 올 것입니다.", "비가 올 거예요."), ("정확한 정보입니다.", "정확한 정보예요."),
    ("좋은 사람들입니다.", "좋은 사람들이에요."), ("한 줄입니다.", "한 줄이에요."),
    // Verbs that only look like "is"
    ("맑아 보입니다.", "맑아 보여요."), ("비용을 줄입니다.", "비용을 줄여요."), ("기계가 움직입니다.", "기계가 움직여요."),
    // Irregular stems
    ("조금 춥습니다.", "조금 추워요."), ("어렵습니다.", "어려워요."), ("가깝습니다.", "가까워요."), ("환자를 돕습니다.", "환자를 도와요."),
    ("보호구를 입습니다.", "보호구를 입어요."), ("손을 잡습니다.", "손을 잡아요."), ("음악을 듣습니다.", "음악을 들어요."), ("문을 닫습니다.", "문을 닫아요."),
    ("집을 짓습니다.", "집을 지어요."), ("손을 씻습니다.", "손을 씻어요."), ("그렇습니다.", "그래요."), ("하늘이 파랗습니다.", "하늘이 파래요."),
    ("회사마다 다릅니다.", "회사마다 달라요."), ("잘 모릅니다.", "잘 몰라요."), ("법을 따릅니다.", "법을 따라요."), ("노래를 부릅니다.", "노래를 불러요."),
    ("이르렀습니다.", "이르렀어요."), ("제품을 만듭니다.", "제품을 만들어요."), ("줄어듭니다.", "줄어들어요."), ("압니다.", "알아요."), ("깁니다.", "길어요."),
    ("문제가 생깁니다.", "문제가 생겨요."), ("바쁩니다.", "바빠요."), ("큽니다.", "커요."), ("글을 씁니다.", "글을 써요."), ("쉽습니다.", "쉬워요."),
    ("계획을 세웁니다.", "계획을 세워요."), ("바뀝니다.", "바뀌어요."), ("커피를 마십니다.", "커피를 마셔요."), ("서울에 삽니다.", "서울에 살아요."),
    ("빵을 삽니다.", "빵을 사요."), ("봅니다.", "봐요."), ("줍니다.", "줘요."), ("맡깁니다.", "맡겨요."), ("추위에 떱니다.", "추위에 떨어요."),
    // Respectful forms, questions, requests
    ("안녕하십니까?", "안녕하세요?"), ("어떻습니까?", "어때요?"), ("맞습니까?", "맞아요?"), ("이것이 무엇입니까?", "이것이 무엇이에요?"),
    ("부장님이 계십니다.", "부장님이 계세요."), ("창문을 닫으십시오.", "창문을 닫으세요."), ("걱정하지 마십시오.", "걱정하지 마세요."),
    ("확인하시기 바랍니다.", "확인하세요."), ("사용하시겠습니까?", "사용하시겠어요?"),
    // Although
    ("맞습니다만, 예외가 있습니다.", "맞지만, 예외가 있어요."), ("기준입니다만 바뀝니다.", "기준이지만 바뀌어요."), ("합니다만, 늦습니다.", "하지만, 늦어요."),
    // Several sentences, brackets, lines, marks
    ("비가 옵니다. 우산이 필요해요. 바람도 붑니다.", "비가 와요. 우산이 필요해요. 바람도 불어요."),
    ("보관해야 합니다 (제38조).", "보관해야 해요 (제38조)."), ("첫째입니다\n둘째입니다", "첫째예요\n둘째예요"), ("**필요합니다**", "**필요해요**"),
    // Left alone
    ("비가 오니까 우산을 챙기세요.", "비가 오니까 우산을 챙기세요."), ("그러니까 괜찮아요.", "그러니까 괜찮아요."), ("사실이 아니다.", "사실이 아니다."),
    ("법에는 “사업주는 보건조치를 하여야 합니다.”라고 적혀 있습니다.", "법에는 “사업주는 보건조치를 하여야 합니다.”라고 적혀 있어요."),
    ("\"첨부합니다. 감사합니다.\" 이렇게 쓰면 됩니다.", "\"첨부합니다. 감사합니다.\" 이렇게 쓰면 돼요."),
    ("뜻은 “안전”입니다.", "뜻은 “안전”이에요."), ("뜻은 “보호구”입니다.", "뜻은 “보호구”예요."), ("27\" 화면입니다.", "27\" 화면이에요."),
    ("It's raining.", "It's raining."), ("정상에 이릅니다.", "정상에 이릅니다."),
]
for (formal, polite) in sentences {
    check(formal.replacingOccurrences(of: "\n", with: " / "), PoliteStyle.polite(formal), polite)
    check("  twice is the same", PoliteStyle.polite(polite), polite)
}

// A quotation that goes on over two spoken sentences
var style = PoliteStyle()
let pieces = ["이렇게 쓰면 됩니다. “점검을 마쳤습니다.", "결과를 보고드립니다.” 더 짧게도 됩니다."].map { style.next($0) }
check("quotation over two pieces", pieces.joined(separator: " "), "이렇게 쓰면 돼요. “점검을 마쳤습니다. 결과를 보고드립니다.” 더 짧게도 돼요.")

// The app's own sentences: no string in the code ends formally. Words the app only listens for are named here
let listenedFor = ["FreeCommand.swift", "MeetingSegmenter.swift", "PoliteStyle.swift"]
// Never said by the app: the recognition's self-test, a sentence heard in the demo, instructions to the model
let silent = ["오늘 회의는 안전보건 교육 일정부터 확인하겠습니다", "이 구역 기준은 50ppm입니다", "never 합니다체", "never in ~습니다"]
if CommandLine.arguments.count > 1 {
    let root = CommandLine.arguments[1]
    let files = (FileManager.default.enumerator(atPath: root)?.compactMap { $0 as? String } ?? []).filter { $0.hasSuffix(".swift") }
    check("the code was found", String(files.count > 50), "true")
    for file in files where !listenedFor.contains(where: file.hasSuffix) {
        let code = (try? String(contentsOfFile: root + "/" + file, encoding: .utf8)) ?? ""
        for (number, line) in code.components(separatedBy: "\n").enumerated() {
            let text = line.components(separatedBy: "//")[0]
            guard text.range(of: "[가-힣](니다|니까|십시오)[.!?\" ”]", options: .regularExpression) != nil, !silent.contains(where: text.contains) else { continue }
            failures += 1
            print("  FAIL formal sentence in \(file):\(number + 1): \(text.trimmingCharacters(in: .whitespaces))")
        }
    }
}

print(failures == 0 ? "All good" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
