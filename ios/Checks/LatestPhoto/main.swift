import Foundation

// Checks for questions about the latest photo: the real app code (LatestPhoto.swift), run before every build.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

for text in [LatestPhoto.request, "최근 찍은 사진 분석해 줘", "사진분석", "사진 분석해 줘", "마지막으로 찍은 사진 설명해 줘", "최근에 찍은 사진 뭐야?", "사진첩에서 최근 사진 봐 줘",
             "최근 찍은 사진을 클로드에서 분석해 주세요", "최근 사진에서 유통기한이 언제야?", "마지막 사진 몇 볼트라고 써 있어?", "Analyze my latest photo"] {
    check(LatestPhoto.asksForLatest(text), "latest photo: \(text)")
}
for text in ["이거 뭐야?", "사진 찍어서 분석해 줘", "사진 찍어 줘", "방금 찍은 사진 더 자세히 설명해 줘", "최근 뉴스 알려 줘", "이 라벨 분석해 줘", ""] {
    check(!LatestPhoto.asksForLatest(text), "as before: \(text)")
}

print(failures == 0 ? "All latest photo checks passed" : "\(failures) latest photo check(s) FAILED")
exit(failures == 0 ? 0 : 1)
