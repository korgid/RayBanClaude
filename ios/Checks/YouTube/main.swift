import Foundation

// Checks for the YouTube playlists: the real app code (YouTubePage.swift), run before every build.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

let list = "PLMC9KNkIncKtPzgY-5rmhvj7fax8fdxoj"
let html = #"""
{"url":"/watch?v=ekr2nIex040\u0026list=PLMC9KNkIncKtPzgY-5rmhvj7fax8fdxoj\u0026index=1"},{"url":"/watch?v=0rW7Fbm4S7g\u0026list=PLMC9KNkIncKtPzgY-5rmhvj7fax8fdxoj"},
{"url":"/watch?v=ekr2nIex040\u0026list=PLMC9KNkIncKtPzgY-5rmhvj7fax8fdxoj"},{"url":"/watch?v=aaaaaaaaaaa"},{"url":"/watch?v=bbbbbbbbbbb\u0026list=PLother00000000"},
{"url":"/watch?v=ccccccccccc\u0026list=PLMC9KNkIncKtPzgY-5rmhvj7fax8fdxojX"},<a href="/watch?v=u2ah9tWTk-_&amp;list=PLMC9KNkIncKtPzgY-5rmhvj7fax8fdxoj">
"""#
check(YouTubePage.videoIds(in: html, listId: list) == ["ekr2nIex040", "0rW7Fbm4S7g", "u2ah9tWTk-_"], "the playlist's own videos, each once, in order; nothing else")
check(YouTubePage.videoIds(in: "", listId: list).isEmpty && YouTubePage.videoIds(in: "<html>Sign in</html>", listId: list).isEmpty, "private playlist or no answer: nothing")
check(YouTubePage.url(listId: list)?.absoluteString == "https://www.youtube.com/playlist?list=\(list)&app=desktop", "address of the page")

// A saved page can be given for a try by hand: youtube-checks page.html PL…
if CommandLine.arguments.count == 3, let page = try? String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8) {
    print("\(YouTubePage.videoIds(in: page, listId: CommandLine.arguments[2]).count) videos in the given page")
}

print(failures == 0 ? "All YouTube checks passed" : "\(failures) YouTube checks FAILED")
exit(failures == 0 ? 0 : 1)
