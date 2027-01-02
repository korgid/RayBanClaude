import Foundation

/// Decides whether a question needs a camera image – as with Meta AI, a photo is only taken then.
///
/// “What is this?”, “Read this out”, “What does the sign say?”, “Take a photo” → photo.
/// “Set a timer”, “What will the weather be like?” → no photo. If Claude asks for an image anyway,
/// it triggers one itself (tool request_photo/take_photo). When in doubt, no photo.
enum VisionIntent {
    /// Whole words that imply an image (“sieh mal”, “lies vor”, “look”) – not “sieht” as in “Wie sieht das Wetter aus?” (“What's the weather like?”)
    private static let visualWords: Set<String> = [
        "sieh", "siehst", "seht", "lies", "liest", "bild", "bilder", "qr", "look", "see", "read",
        "mira", "mirá", "mire", "mirame", "miren", "lee", "leé", "lea", "imagen", "imágenes",
    ]

    /// Word prefixes that almost always imply an image (“schau” also matches “schaust”, “describ” matches “describe”)
    private static let visualStems = [
        "schau", "guck", "anschau", "anguck", "betracht", "lese", "vorles", "entziffer", "erkenn",
        "identifizier", "beschreib", "foto", "fotografier", "kamera", "knips",
        "schild", "etikett", "typenschild", "aufkleber", "zettel", "speisekarte", "menükarte", "verpackung",
        "display", "bildschirm", "barcode", "strichcode", "photo", "picture",
        "describe", "identif", "recogni", "camera", "snap", "label", "menu", "packag", "screen",
        "cámara", "camara", "etiquet", "letrero", "cartel", "menú", "pantalla", "envase", "código", "codigo",
        "identific", "reconoc", "descrip", "descríb",
    ]

    /// Deictic phrases (“das hier”, “vor mir”, “this one”) – together with a question word, a request for an image
    private static let deicticPhrases = [
        "das hier", "dies hier", "der hier", "die hier", "das da", "dieses ding", "dieses teil",
        "vor mir", "in meiner hand", "hier vorne", "was ich sehe", "was ich gerade sehe",
        "this one", "this thing", "in front of me", "in my hand", "what i see", "what i'm looking at",
        "esto de acá", "esto de aca", "esto de aquí", "esto de aqui", "lo que veo", "delante de mí", "delante de mi",
        "frente a mí", "frente a mi", "en mi mano", "esto que tengo",
    ]

    /// Short questions that make no sense without an image
    private static let shortVisualQuestions = [
        "was ist das", "wer ist das", "was ist dies", "was sind das", "wie heißt das", "was kostet das",
        "wie viel kostet das", "welche farbe", "welches modell", "was für ein", "was für eine",
        "wie alt ist das", "ist das echt", "kann man das essen", "what is this", "what's this",
        "who is this", "what are these", "what does this say", "how much is this", "how much does this cost",
        "what color", "which model", "what kind of", "is this real", "can i eat this",
        "qué es esto", "que es esto", "qué es eso", "que es eso", "qué son estos", "que son estos", "quién es este",
        "quien es este", "cuánto cuesta esto", "cuanto cuesta esto", "de qué color", "de que color", "qué modelo",
        "que modelo", "es real esto", "esto es real", "se puede comer esto", "qué tipo de", "que tipo de",
    ]

    /// Korean attaches endings to words, so these are matched anywhere in the sentence
    /// (“이거 뭐야?”, “저 간판 읽어 줘”, “사진 찍어 줘”, “내가 보는 장면 알려 줘”)
    private static let koreanVisualParts = [
        "보여", "보이", "봐줘", "봐 줘", "봐봐", "봐 봐", "보고 있", "보는", "읽어", "사진", "찍어", "촬영", "카메라",
        "이거", "이건", "이게", "이것", "저거", "저건", "저게", "저것", "요거", "내 앞", "눈앞", "눈 앞", "손에",
        "장면", "앞에 있는 거", "앞에 있는 게", "여기 뭐라고", "간판", "표지", "메뉴판", "라벨", "화면", "바코드", "큐알", "설명서", "글씨", "글자", "포장", "성분표",
    ]

    /// "오늘 일정 읽어 줘", "내일 일정 보여 줘" mean the calendar on the iPhone – no camera, no light on the glasses …
    private static let calendarWords = ["일정", "캘린더", "스케줄"]
    /// … unless something in view is meant ("이 일정표 읽어 줘", "일정 적힌 종이 봐 줘")
    private static let inViewWords = ["일정표", "사진", "찍어", "촬영", "카메라", "이거", "이건", "이게", "이것", "저거", "저건", "저게", "저것",
                                      "앞에", "눈앞", "문서", "서류", "종이", "간판", "표지", "게시판", "화면", "글씨", "글자", "메모지", "칠판"]

    static func asksForCalendar(_ text: String) -> Bool {
        calendarWords.contains { text.contains($0) } && !inViewWords.contains { text.contains($0) }
    }

    /// "회의 요약 읽어 줘", "독서 기록 보여 줘": what the app has kept, not something in view
    /// Example: "지난 회의 기록 보여 줘" – https://regex101.com/?regex=%ED%9A%8C%EC%9D%98%20%3F(%EB%82%B4%EC%9A%A9%7C%EA%B8%B0%EB%A1%9D)
    private static let records = "회의록|(회의|회의 ?듣기|독서|번역|통역|대화) ?(내용|기록|노트|요약)|^(지난 |최근 |마지막 )?(기록|요약)"

    static func asksForRecords(_ text: String) -> Bool {
        text.range(of: records, options: .regularExpression) != nil && !inViewWords.contains { text.contains($0) }
    }

    /// "메모 전체 읽어 줘", "나머지도 읽어 줘" right after the calendar was read: still the entry, not something in view
    private static let entryWords = ["메모", "내용", "참석", "설명", "나머지", "전체", "전부", "번째", "장소", "주소", "링크"]

    static func followsCalendar(_ text: String) -> Bool {
        entryWords.contains { text.contains($0) } && !text.contains("설명서") && !inViewWords.contains { text.contains($0) }
    }

    /// "안전보건표지 설치 기준 알려 줘", "이 문장을 영어로 보여 줘": a question about knowledge, not about something in view.
    /// The camera and its light stay off; Claude can still ask for a photo
    private static let knowledgeWords = ["법", "조항", "시행령", "시행규칙", "기준", "개정", "영어로", "한국어로", "번역", "뉴스", "뜻이", "의미"]
    private static let pointingWords = ["이거", "이건", "이게", "이것", "저거", "저건", "저게", "저것", "요거", "사진", "찍어", "촬영", "카메라", "앞에", "내 앞", "눈앞", "눈 앞",
                                        "손에", "읽어", "봐줘", "봐 줘", "봐봐", "봐 봐", "보는", "보고 있", "보이는", "이 표지", "저 표지", "이 간판", "이 서류", "이 문서", "이 라벨"]

    static func asksForKnowledge(_ text: String) -> Bool {
        knowledgeWords.contains { text.contains($0) } && !pointingWords.contains { text.contains($0) }
    }

    /// Words and endings that only look like one of the above: "토요일이거나", "보이스피싱", "시험 보는 날", "이것저것".
    /// And "사진 찍지 마": the opposite of a wish.
    /// "내가 보는 장면" is a wish, "가 보는" and "간 보는" are not: these need a space in front.
    /// Example: "토요일이거나" – https://regex101.com/?regex=(%3F%3C%3D%5B%EA%B0%80-%ED%9E%A3%5D)%EC%9D%B4%EA%B1%B0(%EB%82%98%7C%EB%93%A0%7C%EB%8B%88)
    private static let lookalikes = "(?<=[가-힣])이거(나|든|니)|이것저것|보이(스|콧|차|쉬|저)|(시험|면접|선|맛|손해|이익|이득|득|눈치|흉) ?(을 |를 )?보는|(^| )(가|간|장) ?보는|(와|해|먹어|써|물어|읽어|입어|들어) ?보는"
        + "|(사진|화면|카메라)?[가-힣 ]{0,6}(찍|촬영하|보여 ?주|읽)지 ?(마|말)[가-힣]*"
        // "날씨 알아봐 줘" is no "봐 줘"; "피곤해 보여", "영화 보는 중", "책 읽어야 해" are about something else
        // Example: "맛집 찾아봐 줘" – https://regex101.com/?regex=(%EB%AC%BC%EC%96%B4%7C%EC%95%8C%EC%95%84%7C%EC%B0%BE%EC%95%84)%20%3F%EB%B4%90%20%3F(%EC%A4%98%7C%EB%B4%90)
        + "|(물어|알아|찾아|생각해|계산해|말해|들어|적어|만들어|비교해|검색해|(?<![가-힣])해) ?봐 ?(줘|봐|주)|[아어해커려] ?보(여|이)(?! ?줘)|(영화|드라마|티비|텔레비전|방송|유튜브|축구|야구|농구|경기|공연|연극|미래)(를|을)? ?보는"
        + "|읽어(야| ?주는)"

    /// Said about the talk itself or about such things in general: "이건 비밀인데", "이거 말고 다른 얘기", "손에 땀이 나", "카메라 추천해 줘",
    /// "사진 잘 찍는 법", "재미있는 이야기 읽어 줘" (but "이 이야기 읽어 줘" points at something).
    /// Example: "사진 잘 찍는 법" – https://regex101.com/?regex=%EC%82%AC%EC%A7%84%20%3F(%EC%9D%84%20)%3F(%EC%9E%98%20)%3F%EC%B0%8D%EB%8A%94%20%3F(%EB%B2%95%7C%EB%B0%A9%EB%B2%95)
    private static let onlyTalk = "이(건|거) ?비밀|이(거|건) ?(건너|넘어 ?가|그만|됐|나중에|패스)|이(거|것|건) ?말고|이(거|것)[은도만]?( 좀| 꼭)? ?기억|손에 ?땀|눈 ?앞이 ?(깜깜|캄캄)|포장 ?(마차|이사)|(카메라|사진기) ?추천|바코드(가|는|란) ?(뭐|무엇)"
        + "|사진 ?(을 )?(잘 )?찍는 ?(법|방법)|(?<!(^|[ ])[이저] )(이야기|동화|(?<![가-힣])시)[를을]? ?(하나 |한 ?편 |좀 )?읽어"
        // Kept on the iPhone or in the net, not in view: "문자 읽어 줘", "지도 보여 줘"; words that only contain one: "사진관", "화면 밝기"
        // Example: "온 문자 읽어 줘" – https://regex101.com/?regex=(%EC%B9%B4%ED%86%A1%7C%EB%AC%B8%EC%9E%90)%20%3F(%EC%9D%84%7C%EB%A5%BC)%3F%20%3F%EC%9D%BD%EC%96%B4
        + "|(?<!(^|[ ])[이저] )(카톡|문자|메시지|메일|알림|뉴스|기사|할 ?일|답|대답|답변|지도|설정|요금|목록)(을|를)? ?(온 ?거 ?|내용 ?)?(좀 |다 |다시 )*(읽어|보여)"
        + "|사진(관|사(?![가-힣])|작가|사 )|촬영 ?(기사|팁|감독)|화면 ?밝기|(휴대폰|핸드폰|아이폰|컴퓨터|노트북|앱) ?화면|(카메라|촬영) ?소리|글자 ?수|손에 ?(잡히는|손)|(간판|표지판|바코드|라벨) ?(종류|만드|발명|프린터|제작)"
        + "|이(거|것)(도|만)? ?(하나만? ?)?(더 ?|좀 ?)*물어|이건 ?(내|제|그냥) ?생각"

    /// "이 꽃 이름이 뭐야", "저 건물 뭐야": things one points at and cannot mean without seeing them
    /// Example: "저 건물" – https://regex101.com/?regex=(%5E%7C%20)%5B%EC%9D%B4%EC%A0%80%5D%20(%EA%BD%83%7C%EB%82%98%EB%AC%B4%7C%EA%B1%B4%EB%AC%BC)
    /// and with a question behind it anything else: "이 버튼 뭐야", "이 약 먹어도 돼" - but not "이 말 뭐야", which is about the talk
    private static let pointedAt = "(^| )[이저] (꽃|나무|건물|벌레|버섯|옷|열매)|뭐라고 ?(적혀|적힌|써|쓰여|쓰인|씌어)|^(지금 )?무슨 색|^(지금 )?(내 |바로 )?앞에 ?(뭐|누)"
        + "|(^| )[이저] (?!말|뜻|얘기|이야기|문장|단어|노래|소리|중|때|정도|다음|외에|밖에|사람|분|법|회의|일정|앱)[가-힣]{1,6}( 이름)?(이|은|는|가)? ?(뭐야|뭐예요|뭐지|뭔지|얼마야|얼마예요|무슨 (색|종)|어떻게 (써|쓰|켜|사용)|먹어도|칼로리)"

    static func needsImage(_ text: String) -> Bool {
        let lowered = text.lowercased().replacingOccurrences(of: lookalikes, with: " ", options: .regularExpression)
            .replacingOccurrences(of: onlyTalk, with: " ", options: .regularExpression)
        if asksForKnowledge(lowered) { return false }
        if asksForCalendar(lowered) || asksForRecords(lowered) { return false }
        if koreanVisualParts.contains(where: { lowered.contains($0) }) { return true }
        if lowered.range(of: pointedAt, options: .regularExpression) != nil { return true }
        let words = lowered.components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }
        if words.contains(where: { word in visualWords.contains(word) || visualStems.contains { word.hasPrefix($0) } }) {
            return true
        }
        if deicticPhrases.contains(where: { lowered.contains($0) }) { return true }
        return shortVisualQuestions.contains { phrase in
            guard let range = lowered.range(of: phrase) else { return false }
            // “Was ist das?” at the end of a sentence – not “Was ist das Wetter morgen?”
            let rest = lowered[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            return rest.isEmpty || rest.split(separator: " ").count <= 2 || phrase.hasPrefix("welch") || phrase.hasPrefix("was für") || phrase.hasPrefix("which") || phrase.hasPrefix("what color") || phrase.hasPrefix("what kind") || phrase.hasPrefix("de qué") || phrase.hasPrefix("de que") || phrase.hasPrefix("qué modelo") || phrase.hasPrefix("que modelo") || phrase.hasPrefix("qué tipo") || phrase.hasPrefix("que tipo")
        }
    }
}
