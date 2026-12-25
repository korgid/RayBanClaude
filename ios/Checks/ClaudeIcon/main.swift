import Foundation

// Checks for the Claude app's icon from the App Store: the real app code (ClaudeIconLookup.swift).

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

func answer(id: Int = ClaudeIconLookup.appId, seller: String = "Anthropic PBC", picture: String = "https://is1-ssl.mzstatic.com/a/512x512bb.jpg") -> Data {
    Data(#"{"resultCount":1,"results":[{"trackId":\#(id),"sellerName":"\#(seller)","artworkUrl512":"\#(picture)"}]}"#.utf8)
}

check(ClaudeIconLookup.lookupURL != nil, "the address is valid")
check(ClaudeIconLookup.pictureURL(in: answer())?.host == "is1-ssl.mzstatic.com", "the Claude app's picture")
check(ClaudeIconLookup.pictureURL(in: answer(id: 1)) == nil, "another app: no")
check(ClaudeIconLookup.pictureURL(in: answer(seller: "Somebody")) == nil, "another seller: no")
check(ClaudeIconLookup.pictureURL(in: answer(picture: "https://example.com/a.jpg")) == nil, "another server: no")
check(ClaudeIconLookup.pictureURL(in: answer(picture: "http://is1-ssl.mzstatic.com/a.jpg")) == nil, "not encrypted: no")
check(ClaudeIconLookup.pictureURL(in: Data(#"{"resultCount":0,"results":[]}"#.utf8)) == nil, "not in the store: no")
check(ClaudeIconLookup.pictureURL(in: Data("<html>".utf8)) == nil, "no answer: no")

let now = Date()
let day: TimeInterval = 24 * 60 * 60
check(ClaudeIconLookup.isDue(savedAt: nil, now: now), "nothing kept: fetch")
check(!ClaudeIconLookup.isDue(savedAt: now.addingTimeInterval(-day), now: now), "kept yesterday: do not fetch")
check(ClaudeIconLookup.isDue(savedAt: now.addingTimeInterval(-40 * day), now: now), "kept 40 days: fetch again")

print(failures == 0 ? "All icon checks passed" : "\(failures) icon checks FAILED")
exit(failures == 0 ? 0 : 1)
