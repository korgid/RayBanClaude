import Foundation

/// Words the speech recognizer should expect in a meeting: environment, health and safety terms it otherwise
/// writes by sound or replaces with everyday words. Apple advises to stay at about a hundred phrases.
enum MeetingVocabulary {
    /// Apple's limit for the phrases of one recognition ("no more than 100")
    static let maxHints = 100

    /// The phrases for a meeting recognition: the wake words first (they must never be cut), then as many terms
    /// as the limit leaves room for
    static func hints(with wakeWords: [String]) -> [String] {
        Array((wakeWords + terms).prefix(maxHints))
    }

    static let terms: [String] = [
        // Laws
        "산업안전보건법", "중대재해처벌법", "화학물질관리법", "화관법", "화평법", "대기환경보전법", "물환경보전법",
        "폐기물관리법", "위험물안전관리법", "고압가스 안전관리법", "토양환경보전법", "소음진동관리법", "화재예방법",
        "시행령", "시행규칙", "고시", "과태료", "벌칙",
        // Safety and health
        "위험성평가", "작업환경측정", "특수건강진단", "안전보건교육", "관리감독자", "안전보건관리책임자", "안전관리자",
        "보건관리자", "산업안전보건위원회", "도급", "수급인", "중대재해", "중대산업재해", "아차사고", "근골격계",
        "유해인자", "노출기준", "허용기준", "물질안전보건자료", "MSDS", "공정안전보고서", "PSM", "밀폐공간",
        "국소배기장치", "보호구", "방독마스크", "작업허가서", "TBM", "LOTO", "안전보건관리체계",
        // Chemicals and environment
        "유해화학물질", "영업허가", "취급시설", "장외영향평가", "화학사고예방관리계획서", "유독물질", "사고대비물질",
        "톨루엔", "자일렌", "메틸에틸케톤", "이소프로필알코올", "아세톤", "황산", "염산", "가성소다",
        "배출시설", "방지시설", "배출허용기준", "총량규제", "자가측정", "굴뚝", "TMS", "VOC", "TVOC", "휘발성유기화합물",
        "먼지", "질소산화물", "황산화물", "지정폐기물", "올바로시스템", "폐수", "수질오염물질", "비점오염원",
        "ppm", "ppb", "TWA", "STEL", "LEL", "데시벨",
        // Management systems and reporting
        "ISO 14001", "ISO 45001", "내부심사", "부적합", "시정조치", "경영검토", "ESG", "온실가스", "탄소중립",
        "스코프 원", "스코프 투", "스코프 쓰리", "지속가능경영보고서", "EHS",
    ]
}
