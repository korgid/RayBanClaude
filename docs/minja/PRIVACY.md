# 민자 개인정보처리방침

시행일: 2026년 12월 31일

민자는 개인이 자기 기기에서 쓰는 비상업용 앱이에요. 개발자가 운영하는 서버가 없고, 개발자는 사용자의 정보를 모으지 않아요.

## 구글 사용자 데이터

- **권한:** `drive.file` 하나만 요청해요. 민자가 만든 파일과 폴더만 다룰 수 있고, 드라이브의 다른 파일은 볼 수 없어요.
- **쓰는 곳:** 책을 읽어 준 소리 파일과 설명 노트를 사용자 자신의 드라이브에 저장하는 데만 써요.
- **보관:** 로그인 정보(토큰)는 아이폰의 키체인에만 저장돼요.
- **제공:** 구글에서 받은 정보를 팔거나, 광고에 쓰거나, 다른 곳에 넘기지 않아요.
- **끊기:** 앱 설정에서 연결을 끊으면 토큰이 아이폰에서 지워져요. 권한은 [구글 계정의 연결 화면](https://myaccount.google.com/connections)에서 없앨 수 있어요. 이미 저장된 파일은 사용자의 드라이브에 남고, 사용자가 직접 지울 수 있어요.

민자가 구글 API에서 받은 정보를 쓰는 방식은 제한된 사용 요건을 포함한 [Google API 서비스 사용자 데이터 정책](https://developers.google.com/terms/api-services-user-data-policy)을 따라요.

## 다른 서비스로 가는 정보

사용자가 기능을 쓸 때만, 그 기능에 필요한 내용이 해당 서비스로 전송돼요.

- **Anthropic(Claude API):** 질문한 글, 분석할 사진, 설명에 필요한 글
- **Open-Meteo:** 날씨를 물을 때 대략의 위치
- **애플 지도, 카카오맵, 카카오내비, 카카오톡, 유튜브:** 사용자가 부탁한 장소, 메시지, 영상
- **ElevenLabs:** 사용자가 직접 키를 넣어 그 목소리를 켰을 때만 읽을 글
- **GitHub:** 받아쓰기와 목소리 엔진 파일을 처음 한 번 내려받을 때만 연결해요. 보내는 개인 정보는 없어요.

## 문의

이 저장소의 [Issues](https://github.com/korgid/RayBanClaude/issues)에 남겨 주세요.

---

# Privacy policy (English)

Minja is a non-commercial app for personal use. The developer runs no server and collects no user data.

**Google user data:** the app asks only for the scope `drive.file` and can reach only files it created. It uses the access solely to save the user's own reading recordings and notes to the user's own Google Drive. Pictures of the pages are not saved; they stay on the iPhone only until they have been read, and are deleted then. Tokens are kept in the iPhone's keychain. Data received from Google is not sold, not used for advertising and not passed on. Disconnecting in the app's settings deletes the token from the iPhone; access can be revoked in the [Google Account](https://myaccount.google.com/connections). Minja's use of information received from Google APIs adheres to the [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy), including the Limited Use requirements.

**Other services** receive only what a feature needs when the user uses it: Anthropic (questions, photos), Open-Meteo (approximate position), Apple Maps, Kakao and YouTube (requested places, messages, videos), ElevenLabs (text to speak, only if the user turned it on with an own key). The speech and voice models are downloaded once from GitHub; no personal data is sent.
