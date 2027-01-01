import Foundation

/// "네" or "아니요" to a question of the app, kept apart from the screen so that the build can check it (ios/Checks/Conversation).
/// A yes opens a route or raises the limit, so a word that only begins like one ("네이버", "예산", "응급실") must not count,
/// and "보내지 마" is a no although it contains "보내".
enum YesNo {
    /// nil = neither: probably something new
    static func of(_ text: String) -> Bool? {
        let words = text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        let compact = words.joined()
        guard !compact.isEmpty else { return nil }
        if matches(compact, koreanNo) || words.contains(where: { others.no.contains($0) || matches($0, koreanNoWord) }) { return false } // when in doubt, deny
        if matches(compact, koreanLater) { return false }
        let rest = words.drop { fillers.contains($0) }
        if let first = rest.first, matches(first, koreanYesWord) { return true }
        if matches(compact, koreanDo) { return true }
        return words.contains { others.yes.contains($0) } ? true : nil
    }

    /// Example: "보내지 마", "하면 안 돼", "필요 없어" – https://regex101.com/?regex=(%EC%A7%80%EB%A7%88%7C%EC%A7%80%EB%A7%90)
    private static let koreanNo = "(지마|지말|안돼|안되|안해|안할|않|하지는마|말아줘|말아요|말자|취소|그만|싫|거부|됐어|됐고|됐습니다|필요없|관둬|관두|안보내|안갈|안가|안열|안켜|안저장|안넣|안올|안찾)"
    private static let koreanNoWord = "^(아니|아닙니다|아뇨|아냐|노|노노|말아|마)(야|요|오|에요|예요|지|다)?$|^아니"
    /// The whole answer to an offer: "괜찮아요", "나중에 할게", "다음에"
    private static let koreanLater = "^(아직|괜찮아|괜찮아요|괜찮습니다|(나중에|다음에)(할게|할게요|하자|해|볼게|볼게요|요)?)$"
    private static let koreanYesWord = "^(예스|그러지|그럴게|그럴게요|할게|할게요|해봐|해봐요|네+|넵|넹|넷|예+|옙|응+|엉|그래|그래요|그럼|그럼요|그러자|그렇게|그러세요|그래줘|좋아|좋아요|좋지|좋습니다|맞아|맞아요|맞습니다|당연하지|당연히|물론|물론이지|물론이에요|오케이|오키|콜|알았어|부탁해|부탁해요|부탁할게|부탁드려요)$"
    /// The thing itself instead of a yes: "보내 줘", "지금 바로 시작해", "카카오맵으로 열어 줘" – the whole answer, or "회의 시작이 언제야" would be one
    private static let koreanDo = "^(어|음|자)?(지금|바로|그냥|그렇게|그거|이거|그것도|얼른|빨리|한도|카카오맵으로|카카오내비로|길|길안내|메시지|문자|전화)*(허용|보내|걸어|시작|해|열어|안내|진행|계속|올려|사용|저장|불러|켜|가자)(해|하|할게|해도돼|도돼|도괜찮아)?(줘|줘요|주세요|봐|봐요|요|자|라)*$"
    private static let fillers: Set<String> = ["어", "음", "아", "자", "저기", "그", "민자야"]

    /// Whole words of other languages the speech language can be set to
    private static let others: (yes: Set<String>, no: Set<String>) = (
        ["ja", "jawohl", "jo", "erlauben", "erlaube", "okay", "ok", "klar", "mach", "yes", "gerne", "anrufen", "senden", "los", "yeah", "yep", "sure", "allow", "approve", "go", "call", "send", "please", "sí", "si", "dale", "claro", "listo", "permitir", "permito", "aprobar", "llamar", "enviar", "manda", "mandá", "vale", "adelante", "bueno"],
        ["nein", "nö", "ne", "nicht", "ablehnen", "lehne", "stopp", "stop", "no", "abbrechen", "nope", "deny", "reject", "cancel", "never", "nop", "nunca", "cancelar", "cancela", "cancelá", "rechazar", "rechaza", "detente", "basta", "not", "don"])

    private static func matches(_ text: String, _ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
}
