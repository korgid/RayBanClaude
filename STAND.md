# Status: RayBan Claude (handover 2026-10-24)

## What it is
Turns Philip's Ray-Ban Meta (Gen 2) or the iPhone into Claude's eyes and ears – "like Meta AI, but with Claude". The iPhone app (wake word "Hey Claude"/"Claudi") talks over Wi-Fi or Tailscale to Claude Code (Claude subscription) on the Windows PC; without a PC, as a fallback, directly via the Claude API. A copy of `mrdulasolutions/visionclaude`, renamed to RayBan Claude and tailored to Ray-Ban Meta Gen 2.

## Calendar and KakaoNavi (branch `claude/claude-style-theme`, 2026-12-23)
- Tool `calendar` (read/add/save/discard, `CalendarStore.swift`, decisions in `CalendarPlanner.swift`): the user's Google calendar through EventKit. An entry is saved only after the user's yes in a later message.
- Route to a calendar entry: KakaoNavi through Kakao's SDK when the native app key is entered in Settings, otherwise KakaoMap.
- With the key every car route goes to KakaoNavi (`CalendarPlanner.opensNavi`), because KakaoMap wants a tap on 안내시작; "카카오맵으로" still opens KakaoMap (branch `claude/kakaonavi-default`, 2026-12-25).
- Checks: `ios/Checks/Calendar/main.swift`, run by `ios-build.yml` before the app is compiled. Not tested on real hardware yet.

### Messages to the own KakaoTalk chat (branch `claude/kakao-talk`, 2026-12-25)
- Tool `kakao_talk`: text to 나와의 채팅 through Kakao's SDK (`KakaoTalkSender.swift`), split into messages of 200 characters (`KakaoTalkPlanner.swift`, checks in `ios/Checks/KakaoTalk`). Only when the user says so. One login under Settings → KakaoTalk; `loginWithKakaoAccount`, because it needs no key in Info.plist.
- Kakao Developers: Kakao Login on, consent item 카카오톡 메시지 전송 on. No review for messages to oneself.
- Only to oneself (user, 2026-12-25). To chosen people: Kakao's API allows app members only before a review (30 a day), and each of them has to be invited and log in; the iPhone shortcut action of KakaoTalk failed on the user's iPhone.
- Login, test message and a meeting summary in two messages work on the user's iPhone. The button "자세히 보기" opened nothing: the message now carries an address for Android only, so that the iPhone should show no button (by Kakao's documentation, not seen on the iPhone yet). The line with the Kakao app's name below stays, Kakao does not allow removing it.

### Reading is back (branch `claude/claude-look`, 2026-12-25)
- The Claude app adds entries, this app reads the same Google calendar (`AppFeatures.offers(calendarAction:)`: only `read`) and drives to an entry: address from the place field, else from title or notes (`CalendarPlanner.goal`); several addresses are asked about.
- An entry that was just added elsewhere, or nothing found: the iPhone is asked to fetch and the calendar is read again for up to 6 seconds. iOS decides itself when it fetches.
- One entry in full (`details`): whole notes up to 3,000 characters, names and answers of the people (never mail addresses), service of an online meeting link. A repeating entry asked for by name: only its next date.
- Calendar questions never switch the camera on (`VisionIntent.asksForCalendar`).

## Car, glasses and phone calls (branch `claude/claude-style-theme`, 2026-12-24)
- With a car connected (Bluetooth or CarPlay) the app is heard on the car first; "안경으로 듣기" / "차로 듣기" by voice, button on the main screen, or shortcut/Siri moves it. The choice for the glasses ends when the car is gone or after an hour without use (`ListeningPlace.swift`, `AudioSessionManager.swift`).
- A call that rings into a conversation pauses it. Declined: the rest is spoken on the device used before. Answered: the app lets go of everything (`CallWatch.swift`, `CallPause`).
- Waiting longer for the user: 2.5 s pause instead of 1.5, 15 s for the first word instead of 7-8; a recognition that ends early no longer ends the question or loses words (`SpokenCommand.swift`).
- Checks: `ios/Checks/Listening/main.swift`. Not tested in a real car yet. Whenever the car's own microphone is used, the car shows a phone call - iOS offers no other way.

## Home, work and places nearby (branch `claude/home-work-places`, 2026-12-24)
- Home and work address by voice (tool `home_work`) or in Settings, checked on the map before saving, stored on the iPhone only (`PlaceStore.swift`, decisions in `PlacePlanner.swift`).
- Every fresh or changed state goes to Claude as a "[Places ...]" block with the district only, never the street. Base: the registered place within 10 km of the iPhone; no position = work on weekdays 8-18, otherwise home; farther away = Claude asks.
- Address not on Apple's map: the middle of its district counts for distances (`exact` = false), routes go to KakaoMap by the address.
- Tool `nearby` searches Apple's map around home, work, here or a named area; `phone_action navigate` takes `place` (home/work) and `place_ref` (a hit).
- Checks: `ios/Checks/Places/main.swift`. Not tested on real hardware yet.

## Power save, ending, locked iPhone, other apps' sound (branch `claude/lock-sleep-end`, 2026-12-25)
- The user's wish: everything has to work with power save, ending and a locked iPhone, and nothing may collide with the Claude app or the Meta glasses.
- Locked: a route or YouTube asked for in a running conversation opens by itself after unlocking (10 minutes, `PhoneActionHandler.openWaiting`). Said to Siri ("안경 클로드 질문"): sound change, power save and "회의듣기 종료" at once; route, playlist, photo and meeting start are kept (`WaitingRequest`) until this app is in front, with a notification to tap. The microphone cannot be switched on from a locked iPhone: iOS wants `AudioRecordingIntent` plus a Live Activity, which needs a widget extension (a second App ID when sideloading). Not built.
- "절전" / "앱 종료" by voice; power save ends a running meeting properly. "클로드 종료" said to this app takes the sound and does not hand it back (not tested whether the Claude app then stays quiet).
- Another app takes the sound (`dropTurn`): the running answer is dropped instead of talking into it later. In a meeting (`SoundHold`) the microphone is not taken back before iOS gives it back, the app is opened, a call is over, or a minute of silence; a notification after 20 s says that listening has paused.
- Answers and meeting summaries finish when the iPhone is locked meanwhile (`BackgroundWork`).
- Checks: `ios/Checks/Rest/main.swift`. Not tested on real hardware yet.

## Look of the Claude app (branch `claude/claude-look`, 2026-12-25)
- The user's wish, with two pictures of the Claude app as the model; design shown first and accepted. White page, menu on the left (`SideMenu.swift`), conversation in `TranscriptView.swift`, one round input field, the functions as round buttons below it (`ContentView.swift`), all colors in `HUDStyle.swift`. No Claude logo or lettering (trademark): the menu says "Adventurer".
- In the input field the microphone gives this app a command; the C beside it opens the spoken conversation in the Claude app; while this app listens or speaks a black button stops it. Menu and buttons take the same ways as spoken commands; microphone and sound are unchanged.
- Which app a button belongs to: the two sound buttons are letters drawn as a sound wave (`WaveLetter.swift`), M = this app listens, C = spoken conversation in the Claude app; C also in the menu and Settings. Both unfilled with a thin ring, alike in light and dark (user, 2026-12-26, one of three drafts). The app icons from the day before did not go with the page and are gone.
- The camera image is only a small card, and only while a camera delivers one.
- `ios-screenshots.yml` takes pictures on a simulated iPhone SE (the user's model) and puts them on the branch `app-screenshots`; the engine is replaced by an empty stand-in there.

## Only four functions (branch `claude/functions-only`, 2026-12-25)
- The user's choice after trying both: the Claude app holds conversations and reads the Google calendar; this app keeps routes (with home/work), meeting listening, photos, and the change between car and glasses. YouTube playlists stay, too (taken out and brought back by the user the same day; `AppFeatures.youTube`).
- The change is between the glasses and any other Bluetooth device, not only a car (user, 2026-12-25): "안경으로 듣기" / "블루투스로 듣기" / "스피커로 듣기" / "차로 듣기". Without a choice a car comes first, otherwise the glasses; a choice for either side ends after an hour without use or when the other device is gone. A speaker without a microphone (no hands-free profile) cannot be chosen: iOS does not offer it to an app. The section "Car, glasses and phone calls" describes the older version.
- YouTube "섞어서": starts at a random one of about the first 100 videos (`YouTubePage.swift`, read from the playlist page; the feed with 15 is the fallback), then the playlist goes on in its own order. A completely shuffled temporary list (`watch_videos?video_ids=`) could not be tried from the cloud (YouTube asks for a robot check there), and whether the iOS app takes it is unknown.
- `AppFeatures.essentialsOnly` (in `MeetingCommands.swift`) filters tools and actions, `DirectClaudeClient.essentials` is the shorter instruction. Everything else is still in the code; `false` brings it back. Data already on the iPhone (notes, memory) is not deleted and stays visible in Settings.

## Latest photo (branch `claude/claude-look`, 2026-12-25)
- "최근 사진 분석해 줘" / "사진분석", or this app's own action "사진분석" (Siri: name of the user's shortcut, or "기능 사진분석"): this app reads the latest photo of the iPhone and explains it aloud (`LatestPhoto.swift`, `ExplainLatestPhotoIntent`, checks in `ios/Checks/LatestPhoto`). A new photo with the glasses ("이거 뭐야?") is unchanged.
- The way through the Claude app was taken out: its shortcut action "사진 분석" has no field for a photo (screenshot of the user's iPhone).

## Functions only, conversations in the Claude app (branch `claude/functions-only`, 2026-12-24)
- The official Claude app holds every conversation (its own voice); this app carries out functions and answers questions about photos. Claude decides with the tool `open_claude`; "클로드랑 대화할래" goes there without the API.
- The user does not want to touch the screen. The Claude app takes no question by voice shortcut (it always starts an empty chat), and a link (`claude://claude.ai/new?q=…`) fills in the text but never sends it. So conversation starts at Claude itself ("시리야, 듣기시작"); a question asked here opens the spoken conversation, where it is asked again.
- The way there is the user's shortcut (default "듣기시작", renamed by the user on 2026-12-25; before "클로드시작"). Missing, broken or leading back to this app: the Claude app is opened directly, with the question written into it (`TalkHandoff.swift`, checks in `ios/Checks/Handoff`).
- This app's own shortcut is called "기능듣기" (user, 2026-12-25); "기능" is also an alternative app name for Siri, so "시리야, 기능듣기" may work without a shortcut of the user's own (not tested).
- Locked iPhone: no other app can be opened, so this app answers briefly itself; and "시리야, 안경 클로드 질문" (`AskIntent`, `SiriAnswer.swift`) lets Siri listen and speak without opening anything - without any personal data, because anyone could ask.
- Settings → Conversation switches back to the old behaviour. Meeting listening is back, see the next section.
- Not tested on real hardware yet: what the shortcut contains, and the Claude app's sound on the glasses.

## Meeting listening with the app's own recognition (branch `claude/meeting-engine`, 2026-12-25)
- Apple's on-device recognition wrote down nothing from a room on the user's iPhone SE 3 with iOS 18 ("No speech detected", whatever the sound's form). Apple's servers are ruled out by the user, iOS cannot be updated (no storage).
- Now: SenseVoice (int8, 240 MB, in the app) run by sherpa-onnx v2.0.4 (`MeetingTranscriber.swift`). A recording of that room made with the same iPhone is written down almost word for word. Nothing leaves the iPhone.
- `MeetingListener.swift` takes the microphone's buffers, `MeetingChunker.swift` cuts them at the first pause after 4 s, at the latest after 12 s. No voice detector: with music under the talk it lost two thirds of the words. Pieces go to the same handler as before (explanations, checks, record, voice commands).
- A piece that is only "회의듣기 종료" ends the meeting; after the wake word only the first sentence is the command.
- Build: `ios/Engine/build.sh` builds the engine for the iPhone and for the build's Mac and fetches the model (pinned by checksum); cached in `ios-build.yml`. Checks: `ios/Checks/Engine/main.swift` runs the real model on real Korean speech on the Mac, also through the 48 kHz microphone path.
- If the model cannot be opened, Apple's recognition takes over and the record says so.
- First record from the iPhone (2026-12-25): every piece written down, 100 s of sound in 2.8 s. Since then: no "wrong" for a misheard word or half a sentence, school terms are explained too, a claim is checked only once about 80 letters are new (an hour costs about 1 dollar instead of 2.3), the meeting ends by itself after 90 minutes instead of 50.
- Second record from the iPhone (glasses as output, 34 of 34 pieces, two terms explained). Since then: answers get room to finish (1000 tokens live, 4000 for the summary) and half an explanation is not read out (`MeetingCommands.isWholeSentence`); a check gives only the fact it rests on; the saved record gets its spacing set right by the fast model after the summary, line by line and only when every letter is unchanged (`respacedLines`); the record's title shows both times as 22:46; the record's diagnostics end with what the meeting cost. An hour is estimated at about 0.9 dollars (checks 0.7, terms 0.1, summary 0.05).
- Everyday words are not explained, a figure that cannot fit is doubted instead of called wrong, answers cut in the middle are counted in the diagnostics.
- Interpretation (user, 2026-12-25: everything that is not Korean, sentence by sentence, in real time, by meaning and not word by word; a long speech must never go uninterpreted): a piece that is mostly not Hangul (`MeetingCommands.isForeign`) goes to the lane `interpret` of `MeetingBriefer` (fast model) instead of to terms and checks. Everything waiting goes out as one request the moment the lane is free; a failed request is sent again with the next piece. The Korean is always spoken (a little faster, never left out); when more than 4 s are waiting to be said the model adds a short line for the ear (`SAY|`) and the record keeps the whole one. The record shows the original with "→ Korean" below it, the summary gets both. While another language is spoken the pieces are 3-8 s instead of 4-12 (`MeetingChunker.quick`; English in a simulated room: 21 % wrong words at 4-12 s, 25 % at 3-8 s, 31 % at 2-6 s). The engine stays at language "ko": English came out the same as with "auto" (50 sentences), Chinese, Japanese and Cantonese only tried with one sentence each. The diagnostics give the time from written down to Korean.
- "회의듣기 시작" starts the meeting without Claude and without words (`MeetingCommands.asksToStart`): one sound as soon as the microphone delivers; words only when it could not start.
- Live translation is its own function beside meeting listening (user, 2026-12-26): menu entry and round button "실시간 번역", by voice "실시간 번역 시작" / "실시간 번역 종료" (`MeetingCommands.asksToInterpret`, `asksToStop(_:interpreting:)`). It is the same listening with `MeetingBriefer.interpretOnly`: speech in another language is interpreted, Korean is only written down - no explanations, no checks - and the pieces are short from the first word. The record is titled "실시간 번역 기록". Meeting listening still interpreted foreign speech when this was written (the user was asked what it should do). Mac compile of this step not run: the user wants no install file before asking for one.
- First interpretation on the iPhone (2026-12-26, English video, 35 interpretations, 1.2 s on average from written down to Korean; the user: better than expected). Since then: the beginning of a sentence at the end of a piece is kept back (`REST|`, `MeetingCommands.interpretation(_:of:)`) and goes out with the next piece, after 6 s without one as it is; the instructions name the recognizer's wrong full stops at the cuts, Hangul only, one voice; the app's own interpretation heard back across two lines counts as echo. Everything spoken ends in ~요 (user): verdicts are "맞아요 / 틀려요 / 확인이 필요해요", the summary too. `PoliteStyle.polite` (branch `claude/own-app-first`) is meant to go over the model's lines as the guarantee.
- Japanese was not translated at all on the iPhone (2026-12-26): the engine, set for Korean, wrote Japanese from the room down as Korean syllables without meaning, which then counted as Korean (reproduced: 7 of 40 sentences in a simulated room, 14 of 40 in a harder one; none with the engine set for Japanese, and Korean still comes out as Korean then). Now the live translation is started for a language (user: "ask me which language"): "일본어 번역 시작" starts at once, "실시간 번역 시작" asks "어떤 언어를 번역할까요?" and takes the answer; menu and round button list English, Japanese, Chinese, Cantonese (`InterpretLanguage`, `MeetingTranscriber.language`). Meeting listening stays set for Korean.
- Not tested with a real model answer: the interpretation itself (no API key in the build environment), its speed, and accented English.
- Not tested on the iPhone yet: a whole hour, and whether the wake word is spelled as expected.

## Listening on between commands (branch `claude/longer-listening`, 2026-12-25)
- The user's wish: after every command the app waits 20 s for the next one instead of going to "Ready" at once; 10/20/30 s in Settings (`ListeningWait` in `SpokenCommand.swift`). Two tones up = listening, two tones down = over.
- Only the time ends the wait: a recognition that gives up, a microphone that is not ready, the glasses still connecting and Siri letting go of the sound no longer end it. Ended early for another reason: a line in the conversation says so.
- After a route or YouTube (switch in Settings, on): the sound mixes with the other app and the iPhone's own microphone listens (`AudioSessionManager.beside`), so the glasses keep music quality. YouTube on a loudspeaker: ends at once as before, lyrics would be commands. The route's own sentences are ignored (`TalkHandoff.isRouteVoice`).
- While another app is in front iOS lets this app open nothing: a second route or video waits until the user comes back to this app.
- Music or the Claude app was interrupted: the same time, then it gets the sound back. Not tested on real hardware yet.

## The app's own voice (branch `claude/natural-voice`, 2026-12-25)
- The user chose voice 1 (female) out of ten samples of Supertonic 3 and wants it instead of the iPhone's voice. It runs on the iPhone in the same sherpa-onnx as the meeting's recognition (`NaturalVoice.swift`), 145 MB more in the app, about 330 MB of memory while in use, given back after 90 s without a word or on a memory warning.
- The model mumbles figures, units and abbreviations: `KoreanReading.swift` writes them as they are said before it gets them, and cuts long sentences at commas so that an answer begins soon. New unit or name read wrongly: add it there and to `ios/Checks/Voice/main.swift`.
- Answers, notices and meeting tips use it. The interpretation in a meeting stays with the iPhone's voice (delay first; switch in Settings), the countdown before a photo always does.
- The iPhone's voice steps in by itself: other languages, too little memory, no sound within 5 s, or two starts in a row in which the app ended. Settings → Language & Voice has the switch back, a sample and how long the last sentence took to make.
- The echo checks (cutting in, meeting) know both the written and the spoken form: "ISO 14001" comes back through the microphone as "아이에스오 만사천일" and would otherwise count as the user's words.
- `ios/Engine/voice.sh` fetches the model (pinned by checksum). The project behind it was archived by Supertone in 2026-07. Model license OpenRAIL-M: its text is in the app (Settings → About) and has to stay with it.
- More natural (branch `claude/voice-polish`, 2026-12-26, the user compared both versions on a page): 0.42 s instead of 0.22 between sentences (`betweenSentences`, in front of the next one, so an answer is over as soon as before); a sentence cut at a comma keeps the comma, so the voice does not fall there; short sentences are made in one go (`KoreanReading.joinable`) while enough is still being heard, never the first one. Still 8 steps: 16 sound a little clearer but take 1.7 times as long in the cloud - decide by the time shown in Settings on the iPhone. Compiled on a Mac (run 51871526954).
- Measured in the cloud only (2 threads, 8 steps): 1-3 s sentences in 0.7-1.1 s, 6 s in 1.6-1.9 s. Not tested on the iPhone yet: speed, memory beside the meeting's recognition, sound with a locked iPhone.

## Commands without the API (branch `claude/free-commands`, 2026-12-25)
- The user's wish: what can be free must be free (subscription Pro, no API credits). Understood and done by the app itself, without the Claude API: route to home, work, an address, a clearly named place or the next calendar entry; registered YouTube playlists; the calendar of a day, a week or the next entry; "회의 요약 카톡으로 보내 줘" (the latest saved summary). They also work over the monthly limit. Meeting start, sound change, power save and ending were free already.
- `FreeCommand.swift` understands the whole sentence or gives nil, and nil means Claude as before: references ("거기", "두 번째"), kinds of places ("주유소"), two wishes, conditions, unknown playlists. A wrong destination is worse than two cents. Every command has examples and counterexamples in `ios/Checks/FreeCommands/main.swift`; add new wording there first.
- `perform` in `SessionViewModel.swift` carries it out with the same code as Claude's tools. When the app cannot do it alone (no home address saved, several addresses in an entry, no summary yet), Claude takes over. What the app did is told to Claude once with the next question.
- Not used during a meeting, with pictures attached, or in the English interface. Not tested on the iPhone yet.

## What the Claude app saved (branch `claude/claude-inbox`, 2026-12-26)
- The user's principle: the Claude app comes first, and what is said there has to be usable here. Its chats cannot be read by another app, so the iPhone's Reminders carry it: the Claude app writes a reminder, this app reads it (`InboxStore.swift`, decisions in `InboxPlanner.swift`, checks in `ios/Checks/Inbox`).
- This app creates the list "안경 앱" once, because the Claude app cannot create lists. Places are reminders with one address; in other lists they count, too, but only with a town in the address. Nothing is copied: deleted in Reminders = forgotten, ticked off = still known, saved again under the same name = the newest address.
- Without the API: "한빛상사로 안내해 줘", "아까 그 거래처로 안내해 줘", "한빛상사 주소 알려 줘", "저장한 주소 알려 줘", "할 일 알려 줘" (open reminders of all lists). A name that only sounds alike, or several that fit: Claude asks, with the tool `claude_inbox` and `saved_ref`.
- Not tested on the iPhone yet: whether the Claude app's Korean voice conversation saves into this list, and reading Reminders with a locked iPhone.

## This app is the main one (branch `claude/own-app-first`, 2026-12-26)
- The user's decision, it replaces "conversations in the Claude app": this app answers every question itself; the Claude app is opened only when the user calls it ("클로드 불러 줘", "클로드랑 대화할래", "듣기시작", the Claude button). `TalkHandoff.asksToTalk` does that without the API; the tool `open_claude` is refused unless the user's own words name the Claude app (`callsClaude`). "대화하자" without a name is meant for this app.
- Back: adding calendar entries (saved only after a yes), places nearby. Still out (`AppFeatures`): timers, alarms, reminders, calls, messages (Siri does them without cost), notebooks, memory, modes. Changing or deleting an entry: the Claude app.
- Weather and fine dust cost nothing: `WeatherPlanner.swift` understands and tells, `WeatherService.swift` asks Open-Meteo (free for private use, no key, CC BY 4.0, named in Settings; position rounded to 0.05 degrees). What the app does not understand alone goes to Claude, which has the same data as the tool `weather`. Fine dust is a model value, not a measuring station. Checks: `ios/Checks/Weather`; the build also reads a real answer of the service (that step may fail without failing the build).
- "이번 달 요금 얼마야" is answered without the API.
- At most 2 web searches per answer, only after the user's yes (next section). Estimated cost: a question 0.5-2.5 cents, with one search about 4-6.
- Questions about law or translation do not switch the camera on unless something in view is meant (`VisionIntent.asksForKnowledge`).
- Compiled on a Mac (run 51851025633). Not tested on the iPhone yet.

### Today's web: "동구에게 물어볼까요?" (2026-12-26)
- The user's choice on a card: a question that needs a fresh search (films, news, prices, changed laws) is not searched here, because the API costs money and the Claude app searches within the subscription. The app asks; "네" opens the Claude app, where the question is said once more; "네가 찾아 줘" searches here.
- `FreshQuestion.swift` recognizes such questions and the answers without the API (examples and counterexamples in `ios/Checks/Fresh/main.swift`). What it does not recognize goes to the model, which has no `web_search` then but the tool `ask_claude`; the app says the question itself and no second request goes out (`ToolOutput.closing`).
- Cases decided here, not by the user: locked iPhone or another app in front = "제가 한 번 찾아볼까요?", searched only after a yes; meeting, a picture just discussed and Siri's own question = searched here directly as before.
- With the search the instruction `searchHere` applies: exact words with year and month, a second search only when the first does not answer, one or two recommendations with the reason, no unrelated lists.
- Compiled on a Mac (run 51871526954, build 202612260947). Not tested with a real model answer or on the iPhone yet.

### From "네" to Claude as fast as possible (2026-12-26)
- The user's wish: what counts is how soon 동구 speaks after a yes. The question is only "동구에게 물어볼까요?"; a clear yes is passed on 0.6 s after it (long enough to tell "네" from "네가 찾아 줘"), "물어봐" and "네가 찾아 줘" after 1 s, everything else after the usual pause (`FreshQuestion.Awaited`, set by `SessionViewModel.offer`). Before the shortcut nothing is said, and the 0.4 s pause for the glasses is gone.
- On glasses or earphones "네" also counts while the question is still being spoken. The question heard back, whole or in pieces, is never the answer (`withoutQuestion`).
- The time after that belongs to Shortcuts and the Claude app. No way to hand the question over was found: "Start Voice Conversation" takes no input.
- Checks: `ios/Checks/Fresh/main.swift`. Not compiled on a Mac (no install file before the user asks) and not tested on the iPhone. To look at there: whether the glasses change from call to music sound without the 0.4 s.

### Between the two apps without waiting (2026-12-26)
- The user's wish: changing between 민자 and 동구 should not be felt. Every way to Claude ("동구 불러 줘", the C button, the model's tool, a yes) is now the same: no sentence, no pause; "동구 불러 줘" counts as complete after 0.6 s, "동구" alone after 1 s ("동구 날씨" may follow) (`TalkHandoff.pause`, `SpeechManager.quickPause`). The shortcut is opened first and the sound let go in the same moment.
- Back: listening no longer waits for the connection in direct mode, the voice model is loaded after the microphone, a microphone still held by Siri or Claude is tried again every 0.1 s (before 0.4), and the tone comes within 0.04 s of the glasses being ready (before 0.1).
- Someone who came back within 8 s was taken for a shortcut that leads in a circle and sent to Claude again. A shortcut that has worked once (`ShortcutTrust.proven`: over there for more than 8 s) is no longer suspected; only an error counts.
- The conversation shows "⏱ 부르신 뒤 클로드를 열기까지", "⏱ 부르신 뒤 듣기까지" and "⏱ 앱이 새로 켜진 뒤 듣기까지". Siri, Shortcuts, the start of the Claude app and the Bluetooth voice link are not ours to shorten. No way without Shortcuts: Claude's links know no voice, and Apple's `RunSystemShortcutIntent` works only in widgets from iOS 27.
- Checks: `ios/Checks/Handoff/main.swift`. Not compiled on a Mac, not tested on the iPhone.

## One tone: every sentence ends in ~요 (branch `claude/own-app-first`, 2026-12-26)
- The user's wish: everything the app says ends in "~요", never in "~니다" - answers, notices, meeting tips, interpretation, summaries, Siri.
- Fixed sentences are written that way; the instructions to the model ask for it; `PoliteStyle.swift` turns formal endings of a generated text round just before it is spoken or shown. Text in quotation marks stays as it is, and so does what the app reads out itself (entries, notes, reminders) and the text of a KakaoTalk message. A word whose stem is not certain stays formal.
- Checks: `ios/Checks/Polite/main.swift`; it also looks through all Swift files for a formal sentence, so a new one fails the build. Compiled on a Mac (run 51851025633, build 202612260705); not heard on the iPhone yet.

## Names: 민자 and 동구 (branch `claude/own-app-first`, 2026-12-26)
- The user's names: "시리야, 민자" = this app (before "기능듣기"), "시리야, 동구" = the voice conversation of the Claude app (the user's own shortcut, before "듣기시작"). They replace the names in the sections above.
- The user makes a shortcut "민자"; so this app registers no phrase of the name alone (two of the same name), only "민자야", "민자 듣기", "민자 질문" and so on. "민자" is one of three `INAlternativeAppNames` (three is Apple's limit); "기능듣기" still works through the entry "기능". The user confirmed on 2026-12-26 that "시리야, 민자" and "시리야, 동구" work with the own shortcuts; the rest is not tried on the iPhone.
- Both names can be changed in Settings → Names (`NamesSection.swift`, `CallNames.swift`): commands, wake word in a meeting, texts, the instruction to the model and the shortcut that is run all follow. What Siri listens for cannot be set by an app: phrases are fixed when the app is built, and the older "Add to Siri" way is reported broken since iOS 18. A button opens the shortcut (`shortcuts://open-shortcut?name=`) with the new name copied.
- A stored "듣기시작" becomes "동구" once. When the shortcut does not exist under its new name, the former one is run at once and from then on first (`TalkHandoff.shortcut`), until it is renamed.
- "민자야, …" in front of a command is cut off (not "민자 고속도로"), "민자" alone is answered. "동구", "동구 불러 줘" and "동구랑 대화할래" open the Claude app; 동구 is also a district, so "동구 날씨", "동구로 가자" and "동구" as the answer to a question stay places.

## The app's own voice in the microphone (branch `claude/own-echo`, 2026-12-26)
- Seen by the user on the iPhone's loudspeaker: the app took "군병원의 예정에", misheard pieces of its own answer, for a question and answered it. Cause: cutting in compared word by word for exact equality, and two misheard words were enough; nothing in the app cancels the echo.
- `OwnVoice.swift` compares by letters (ㄱㅜㄴ…) and allows for a misheard one. Through a loudspeaker (iPhone, car, speaker: everything but `soundIsOnEars`) only "그만", "잠깐" and the like, or the wake word, stop an answer. On glasses and earphones the user may still speak into it, but the new words have to come in a row.
- The last words of an answer heard in the first 2 s of the listening afterwards are taken off (`withoutEnding`), not after a question. The waiting time goes on.
- Checks: `ios/Checks/OwnVoice/main.swift` with this very case. Not tested on the iPhone yet.

## Reading aide "독서시작" (branch `claude/reading-aide`, 2026-12-31)
- The user's wish: "독서시작" = every 5 minutes one or two pictures of the book with the glasses; difficult words and sentences are explained aloud for a middle school pupil. Level, interval, number of pictures and the model are in Settings → 독서. "독서종료", "그만", the banner, the menu or Siri end it.
- Two ways (user, 2026-12-31), chosen in Settings, by the start ("책 읽어 줘", "독서 설명 시작") or while reading ("읽어주기로 바꿔 줘", "설명으로 바꿔 줘"); the choice is kept. **설명** (default): the user reads, pictures and explanations at the interval. **읽어주기**: first picture ten seconds after the start, the text is read aloud with explanations in between; then "책장을 넘겨 주세요" and the next picture ten seconds later (proposed by the coordinator, not yet confirmed) or at once after "넘겼어요".
- Reading aloud: the answer is streamed (`complete(onText:)`), `PageReader` turns it into pieces line by line, so the voice begins before the answer is complete. Places that cannot be read are marked `[?]` by the model, left out, counted and announced; a sentence full of holes is dropped. Sentences read before are not read again; three times the same page ends it. Called away, it goes on with the same piece. Estimate: 0.5 to 0.8 dollars an hour without a break.
- This app analyses the pictures through the API: no way without hands was found to give a photo to the Claude app and get the answer back. Default is the careful model (`claude-sonnet-5-6`, about 0.4 dollars an hour, estimate), switch to Haiku. The monthly limit counts.
- `ReadingPlanner.swift` (commands, prompt, parsing, where the book is, when the next round is due, when it ends; checks in `ios/Checks/Reading`), `ReadingPhoto.swift` (Vision finds the text lines, the book is cut out and enlarged), the flow in `SessionViewModel.swift` under "Reading aide".
- Between two rounds the app holds no microphone and no phone link: `AudioSessionManager.enterQuiet()` = playback that mixes with others, plus a silent sound so that iOS keeps the app running while locked. A call, a route or the Claude app pauses the reading; it goes on when the sound is given back or this app is in front.
- Legibility is the open question. The user has presbyopia and cannot hold the book closer (never tell them to). On their pictures from the glasses (shrunk to 1512×2016 by the upload) an OCR program got 35-41 % of the letters right, at the 1440×1080 of a stream photo 9-31 % depending on the preparation, with the book on a stand 46 % and 38 %, on a close iPhone picture 85 %; from a close picture made smaller, 300 dots per line of print were still enough (83 %), the glasses have about 230 there. These figures compare pictures, they say nothing about Claude.
- So `RayBanManager.captureSharpPhotos` tries the DAT SDK's experimental `Camera.photo` in full resolution first (as Meta's BirdSpotter does: the stream wakes the camera, then steps aside) and falls back to the stream photo for the rest of the reading. The conversation shows size and seconds. Unknown: whether it works with these glasses, how long it takes without the Wi-Fi entries (Meta: minutes over Bluetooth LE before 1.2.0), and with a locked iPhone.
- An original picture (3024×4032, book on a stand, page straightened): 83 % of the letters right, at half size 75 %, at the size of a stream photo 53 %. So full resolution decides. On the left page the last two to four letters of nearly every line vanish in the fold, even in the original.
- Locked iPhone (user, 2026-12-31: reading must go on): the silent sound keeps the app running, and it is checked every second and started again when it has stopped (`keepQuiet`); the book is found in the picture on the processor, because iOS refuses the graphics chip behind a locked screen. While locked there is no listening for "넘겼어요": the next picture comes by time. After a call the reading goes on when iOS gives the sound back. Whether the glasses start their camera then can only be seen on the device.
- First reading on the iPhone (2026-12-31, build 202612311831): pages were photographed and read aloud, but the ends of the lines at the fold were missing ("책 중간이 읽히지 않아"). On the user's original picture these last 1-3 syllables are 5-20 dots wide: stretched sideways most of them can be made out together with the beginning of the next line. Since then (not in that build, not tested with the app): the fold is sent once more, upper and lower half, enlarged and stretched (`ReadingPlanner.foldParts`, only for sharp pictures of two pages, about 0.8 cents per picture taken), and the instructions allow to complete a line end there when strokes are visible and only one word fits.
- The wait before a picture when reading aloud (`readingWait`, 10 s unless changed, 3-60) is in Settings and by voice: "촬영 시간 5초로 바꿔 줘", while reading also "5초 뒤에 찍어 줘".
- Seen by the user (2026-12-31): after the ten seconds nothing was heard, then "촬영할게요", then about ten more seconds. Cause: the camera was woken only after that sentence. Since then (not in build 202612311831): `RayBanManager.prepareForPhotos` wakes it twelve seconds before a picture and changes to the photo function; the shutter sounds when a picture is taken, not when it has arrived; "다 찍었어요. 글을 읽고 있어요." while Claude reads; listening for "넘겼어요" ends when the picture is due. The conversation shows the seconds for waking, receiving and until the first sentence.
- **Asked after every page (user, 2026-12-31; replaces the page turned by time):** reading aloud says "오른쪽을 읽을까요?" after the left page and "책을 넘길게요" after the right one and waits. Yes goes on (the picture at once), no ends, "잠깐만" waits two minutes, "다시 읽어 줘" repeats the page; no answer in 25 s: asked once more, then it ends. The answer of the model holds both pages (`P|left`, `P|right`), so the right one is ready before it is asked for. State in `ReadingSession.question`, words in `ReadingPlanner.reply`.
- For the answers the iPhone's own microphone runs from start to end while reading aloud (`AudioSessionManager.hearsReader`), because iOS lets no app switch it on behind a locked screen; the glasses' microphone stays free for "Hey Meta". SenseVoice listens beside Apple's recognition (`SpeechManager.isAnswer`); 47 of 48 short answers right in a simulated room, a noise becomes "그." and counts as nothing. After a call behind a locked screen the microphone may be gone: said once, then it waits for the iPhone to be opened.
- "촬영할게요" is said only when the camera is ready, the shot follows at once. One picture for a spread when reading aloud (Settings: up to 3). The sound of the next two pieces is made ahead (`prepareToSay`).
- Eleven levels instead of four (`ReadingLevel`), also "설명 수준 고1로 바꿔 줘". Changed in the middle of a reading, by voice or in Settings, it counts from the next explanation on (user, 2026-12-31): explanations not said yet are taken out, also those of the right page, and asked for anew from the text alone while the reading goes on (`readingLevelChanged`, `askNewNotes`); when explaining, the same pictures are asked about again.
- **Four ways to choose from (user, 2026-12-31: "전체 읽기와 설명만 하기가 왜 선택에 없어?"; before, it was "읽어주기/설명" far down in Settings):** read all + explain in between (the one before), read all + explain after the page, read all without explanations, explanations only (`ReadingStyle` = `ReadingMode` + `ReadingNotes`). In Settings (third section now), in the side menu under 독서, by voice ("설명은 한 쪽 다 읽고 해 줘", "전체 읽기만 해 줘", "설명 없이 책 읽어 줘", "설명만 시작"). Changed while reading: from the next page on, without explanations at once.
- Explained after the page: the text without a break, then "둘째 문단 첫 문장의 ‘…’은, …", then the question. The model marks a new paragraph (`BT|`), a heading (`HT|`) and an answer that begins in the middle of a page (`R|`: then no place is named); the app counts sentences and paragraphs (`ReadingPlace`, `PageReader.place`). `unread` keeps the order of the book, `ReadingStep.order` decides what is said next. The note holds the place, too. How well the model marks paragraphs is not known yet.
- Reading speed (`ReadingSpeed`, 70-120 %; at 130 % the recognition got 12 of 88 letters wrong, at 150 % 34): Settings and by voice ("조금 천천히 읽어 줘", "더 빨리 읽어 줘", "보통 속도로 읽어 줘"), from the next piece on, only for the book and its explanations.
- Pauses at full stops (user: too long). In build 202612311831 the next piece was made only after the last one was over: 1.6-2.4 s in the cloud for a piece of 6-9 s, plus 0.25 s silence. Since then made ahead. The voice itself paused 0.4-0.45 s at a full stop within a piece, at 70-80 % speed up to 2.7 s. Now 0.28 s everywhere, divided by the speed (`NaturalVoiceEngine.paced`), 0.35 s more before a paragraph and around explanations (`ReadingPiece.pause`).
- After build 202612312052 the user still found the pauses too long, heard two shutters for one picture, waited long for it and got too little text ("흐려서"). Since then (not in that build): sentences are lined up during the silence of the last one (`AudioDataPlayer.lineUp`, `briefIsSaid`), so nothing is added to the pause; the pause is a choice (`ReadingGap`: 0.08 / 0.15 / 0.28 / 0.45 s, 0.28 unless changed, the user's choice out of three samples; Settings and "마침표에서 더 짧게 쉬어 줘"). Likely cause of the rest, not confirmed by the user's 📸 line yet: the full-resolution picture did not arrive within 20 s, and the small stream photo was taken instead. Now asked for with medium compression (on the user's original: 84 % of the letters at 2.2 MB, 85 % at 0.6 MB, 46 % at stream size), the strongest one after a transfer over 8 s, and waited for up to 45 s while parts keep coming; a second shot is announced, and the conversation says why.
- Records (`ReadingArchive`, `ReadingRecord`): Documents/독서 기록/<start>/ with one m4a for each picture and one note, seen in Files and under Settings → 독서 기록 보기. Google Drive (`GoogleDriveStore`): free, right `drive.file`, needs an iOS client ID of the user's own Google Cloud project (published "In production", otherwise the sign-in ends after 7 days) and one sign-in. No way without it was found: Files offers no Google Drive folder reliably.
- Google keeps "Publish app" locked until the Branding page has a home page, a privacy policy, terms and an authorized domain (seen by the user, 2026-12-31; without terms it does not save): `README.md`, `PRIVACY.md` and `TERMS.md` in `docs/minja`, linked on this branch. Do not delete the branch or move the files without changing the addresses at Google.
- Everything since build 202612311831 up to here: checks on Linux passed; compiled on a Mac, all checks passed, install file `Minja_202612312052` (run 52957512221, commit 57ed0bb); nothing tested on the iPhone or with a real model answer.
- Compiled on a Mac, all checks passed (run 52933866396, build 202612311831, with `claude/meta-first`, the quick change to Claude and the languages of the live translation). Not tested on the iPhone, no real model answer yet.

## "Hey Meta" said into this app (branch `claude/meta-first`, 2026-12-26)
- Seen by the user: while this app listens, Meta AI does not hear "헤이 메타"; this app took it for a question. The glasses' microphone belongs to one side at a time, so the app must never hold it just to wait for its own name (`claude/glasses-standby` does that and is parked).
- `MetaCall.swift` recognizes the call, also misheard, in the 20 s of listening and while an answer is spoken: no answer, no tone, microphone, camera and sound are let go at once. Probably "헤이 메타" has to be said a second time, because the glasses did not hear the first (not tested).
- Not covered: the moment before the recognition has written both words, and the Claude app holding the microphone.
- Checks: `ios/Checks/MetaCall/main.swift`. Not tested on the iPhone.

## The app is called 민자, and Meta AI may open it (branch `claude/app-name-minja`, 2026-12-31)
- The user's decision: the app's name is "민자" instead of "Meta Adventurer Claude"; they will call it in English through Meta. `ko.lproj/InfoPlist.strings` = "민자" (iPhone, Siri), `Info.plist` = "Minja": Meta's SDK takes the name from the plain Info.plist (seen in the binary of 1.2.0: `infoDictionary`, no localized lookup). Bundle identifier, URL scheme and product name are unchanged, so settings, key and records stay. The file is called `Minja_<time>.ipa`.
- "민자" is no longer an `INAlternativeAppName`, because it is the name itself; "안경 클로드" and "기능" stay. Not known: whether "시리야, 민자" still runs the user's shortcut of that name instead of only opening the app.
- The app icon says "민자" below the glasses (user, 2026-12-31; Noto Sans KR), not yet in build 202612312052, which still has "Meta Adventurer".
- `MetaLaunch.swift`: "Hey Meta, open the Minja app" through Meta's experimental `VoiceInvocationsStream`; answered at once, listening starts when the app is in front (iOS allows no microphone before). Switch in Settings, on. No glasses session, microphone or camera is held. Reports of others: works sometimes, Meta advises English and "open the … app"; no report of success in Korean was found; "Minja" may be heard as "ninja".
- Meta AI may keep the old name until the app is registered again. Do not unregister lightly: since 2026-12-09 Meta wants a verified developer account for Developer Mode, and whether a new registration still works then is not known – without it there are no pictures from the glasses.
- Another way without hands and without the glasses' microphone, not tried: "헤이 메타, 민자에게 문자 보내 줘 …" to the user's own number, a message automation in Shortcuts (contains a word, runs at once, also locked) hands the text to "질문하기", and "텍스트 말하기" reads the answer. `AskIntent` returns its answer as a value for that. Open: whether Meta sends such messages in Korean from this iPhone.
- Not tested on the iPhone.

## Goal
- The glasses should feel like Meta AI, but with Claude.
- Camera only on request – no continuous filming; a photo only when the question needs one.
- The glasses take priority for camera, microphone and speakers; the iPhone only steps in.

## Current state
On `main` (version **2.1.0**, 24.10.; v2.0.0 from 19.10. is the latest published release):
- **iOS app** (SwiftUI, Meta DAT SDK 1.0.1, English UI): hands-free wake word even with the iPhone locked, camera only on request, glasses take priority over iPhone/other headsets, phone actions (timer, alarm, reminders, photos, location; call/message/navigation always with confirmation), memory, 11 expert modes, QR pairing, direct mode with API key only as a fallback. Builds in GitHub Actions; `.ipa` without a Mac via Sideloadly (`docs/IPHONE-OHNE-MAC.md`).
- **On the go via the Claude subscription:** the app reaches the PC via Tailscale over mobile data too.
- **Channel server** (`channel/`, Bun, MCP channel for Claude Code) with dashboard at `http://localhost:18790` (local only), conversation history and memory copy on the PC, bridge to the Claude desktop app (tool "glasses").
- **Gateway server** (`server/`, Node/TS) for operation without confirmations; by default only read-only MCP tools.
- **Windows installer** `RayBanClaude-Setup.exe` (Inno Setup, release with checksum): installs Bun + Claude Code, firewall only for home Wi-Fi and Tailscale, link with the Claude app; plus `setup.cmd`/`start.cmd`.
- **Project page** (GitHub Pages, `docs/index.html`, strict CSP) and dashboard in Jarvis look; 39 bugs fixed in `docs/BUGFIXES.md`.

New in 2.1.0 (from the branches of 20.10., merged into `main` on 24.10.):
- **iPhone app in Jarvis look** (from `claude/zealous-pascal-dfcf80`): HUD colors (midnight blue, cyan, gold) centrally in `HUDStyle.swift`, reactor rings around the microphone button (still with "Reduce Motion"). Visuals only, controls unchanged.
- **Glasses gestures** (from `claude/reverent-moore-d93bfa`, Meta's experimental module `MWDATInputs`): double-tap on the touchpad = Claude listens right away, Capture button short press = photo + "What do you see?", Back = cancel. With gestures the glasses session stays open, the camera is added per photo and turns off again 15 s later. Switch *Settings → Ray-Ban Meta → Gestures (experimental)*, **off by default** – then as before: session only for the photo.
- Both branches merged (conflict in `SettingsView.swift` resolved), iOS build green without warnings, simulator smoke test green.

## Done recently
- 2026-10-24: Version 2.1.0 on `main`: iPhone app in Jarvis look + glasses gestures (off by default); handover from the local chats (18.–20.10.) incorporated.
- 2026-10-24: Cloud start hook (Philip's skills in cloud sessions).
- 2026-10-20: Gestures (double-tap, Capture button) and iPhone app in Jarvis look built on separate branches, builds green.
- 2026-10-19: Release v2.0.0. Project page + dashboard in Jarvis look; installer fix; "like Meta AI" (camera on request, pocket mode); glasses take priority; link with the Claude app; on the go via the subscription (Tailscale) + memory; wake word, phone actions, direct mode; security check.
- 2026-10-18: Import as RayBan Claude, security holes fixed, Windows support, Meta DAT 1.0.1, German.

## Open / next steps
- **None of this has been tested on real hardware (glasses + iPhone)** – the most important open point; background listening is also untested.
- Test gestures on real glasses (Settings → Ray-Ban Meta → Gestures): Does the Capture button arrive while the camera is running? Do the glasses additionally take a photo of their own? Does the open session block Meta AI? Then decide whether they should be on by default.
- Publish release v2.1.0 on GitHub (not possible from the cloud session – `gh` has no login there); the workflows then attach Setup.exe and .ipa themselves.
- Add new screenshots in Jarvis look to the README (`docs/images/app-*.png`, 600 px wide) and the project page (embedded, 520 px): they are available as the artifact `ios-screenshots` in the workflow "iOS screenshots"; the download from the cloud failed because of the network allowlist (`*.blob.core.windows.net`).
- Delete the old branches `claude/reverent-moore-d93bfa` and `claude/zealous-pascal-dfcf80` (after Philip's OK).
- Issue #1 (VibeWorks): update dependencies, among others `@anthropic-ai/sdk` 0.135 → 1.3 (major).
- Idea: token protection on foreign Wi-Fi networks – mutual verification without a plain-text token (on Wi-Fi the app only sends the token to the stored home address).
- Known limits: memory leak in the Meta DAT SDK on Gen 2 (~4 MB/min, Meta issue #324) → restart the app in long sessions; Wi-Fi connection HTTP only (with token); prompt injection via camera images cannot be fully avoided.
- Not possible / not yet: tap and hold on the temple (Meta does not release the gesture), live translation, music, reading out notifications; Android app missing.
- The installer is not signed with a paid certificate (SmartScreen warning).

## Important info
- Tests/build: `cd channel && bun test` · `cd server && npm run build` · iOS via `ios-build.yml` (XcodeGen from `ios/project.yml`).
- `codemagic.yaml`: the same iOS build at Codemagic (free Mac minutes), for when GitHub assigns no Mac. Not run yet: needs the user's own Codemagic account.
- Other workflows: `server-tests.yml`, `windows-installer.yml`, `ios-screenshots.yml`, `vibeworks-check.yml`.
- Start: `start.cmd` (Claude Code with `--dangerously-load-development-channels`, NOT with `--dangerously-skip-permissions`).
- Port channel/dashboard: 18790. Data on the PC: `%USERPROFILE%\.claude\channels\raybanclaude` (history 30 days, `.env`).
- Keep the MCP SDK in the channel on `~1.32` (newer ones may negotiate protocol 2026-07-28 → no channel).
- TypeScript rules from the plugin *typescript-patterns-enforcer*; regexes in `channel/lib/patterns.ts`.
- Secrets only in `.env` / `ios/Secrets.xcconfig` (both ignored).
- Sideloadly: sign in with the Apple ID (= email address); a team ID is not needed.

## Philip's requirements
- Repo **public** (github.com/MoinMornhart/RayBanClaude), MIT license.
- **No update function** planned.
- Everything in English (replies, comments, app interface, docs).

This file is kept up to date while working: after every larger step adjust "Current state" and "Open".
