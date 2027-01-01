import SwiftUI

/// Home and work address: everyday questions (weather, restaurants …) are answered for the area around them.
struct PlacesView: View {
    @ObservedObject var store: PlaceStore

    @State private var texts: [PlacePlanner.Kind: String] = [:]
    @State private var results: [PlacePlanner.Kind: PlaceStore.Outcome] = [:]
    @State private var busy: PlacePlanner.Kind?

    var body: some View {
        List {
            Group {
                ForEach(PlacePlanner.Kind.allCases, id: \.self) { section($0) }
                Section {
                    if store.locationDenied {
                        Label(tr("Location is off: the time of day decides (work on weekdays 8–18, otherwise home).", "위치 접근이 꺼져 있어 시간으로 정해요 (평일 8~18시는 회사, 그 밖에는 집)."), systemImage: "location.slash")
                            .foregroundStyle(Color.hudWarn)
                    }
                } footer: {
                    Text(tr("Within 10 km of home or work, answers are for the area around it. Farther away, Claude asks which area you mean. You can also say \"my home address is …\" or \"save this place as work\". The addresses stay on this iPhone; Claude gets the district for its answers, and the full address only when you say it or ask for it.", "집이나 회사에서 10km 안에 있으면 그 주변을 기준으로 답하고, 더 멀리 있으면 어느 지역인지 물어봐요. “우리 집 주소는 …이야”, “여기를 회사로 저장해 줘”라고 말해도 돼요. 주소는 이 아이폰에만 저장해요. Claude에는 답할 때 동네 이름까지만 보내고, 전체 주소는 직접 말하거나 물어볼 때만 보내요."))
                }
            }
            .hudSection()
        }
        .navigationTitle(tr("Home and work", "집·회사 주소"))
        .onAppear { store.places.forEach { texts[$0.key] = $0.value.address } }
    }

    private func section(_ kind: PlacePlanner.Kind) -> some View {
        let text = texts[kind] ?? ""
        return Section {
            TextField(tr("Road address with building number", "도로명 주소와 건물 번호"), text: Binding(get: { texts[kind] ?? "" }, set: { texts[kind] = $0 }), axis: .vertical)
                .autocorrectionDisabled()
            Button(tr("Save", "저장")) { run(kind) { await store.save(text, as: kind) } }
                .disabled(busy != nil || PlacePlanner.clean(text).isEmpty || text == store.places[kind]?.address)
            Button(tr("Use where I am now", "지금 있는 곳으로 저장")) { run(kind) { await store.saveHere(as: kind) } }
                .disabled(busy != nil)
            if store.places[kind] != nil {
                Button(tr("Delete", "삭제"), role: .destructive) {
                    results[kind] = store.remove(kind)
                    texts[kind] = ""
                }
                .disabled(busy != nil)
            }
            if busy == kind {
                ProgressView()
            } else if !PlacePlanner.clean(text).isEmpty, text != store.places[kind]?.address ?? "", results[kind]?.ok ?? true {
                // Closed with "완료" the typed address was gone without a word
                Text(tr("Not saved yet. Press Save.", "아직 저장하지 않았어요. “저장”을 눌러 주세요.")).font(.caption).foregroundStyle(Color.hudWarn)
            } else if let result = results[kind], !result.ok, let note = result.note {
                Text(note).font(.caption).foregroundStyle(Color.hudWarn)
            } else if let place = store.places[kind] {
                Label(place.exact ? tr("Saved: \(place.area)", "저장됨: \(place.area)")
                      : tr("Saved: around \(place.area) (street not on Apple's map)", "저장됨: \(place.area) 기준 (애플 지도에 없는 도로라 구 단위로 계산해요)"),
                      systemImage: "checkmark.circle").font(.caption).foregroundStyle(Color.hudOK)
            }
        } header: {
            HUDLabel(kind.title)
        }
    }

    private func run(_ kind: PlacePlanner.Kind, _ work: @escaping () async -> PlaceStore.Outcome) {
        busy = kind
        Task {
            let result = await work()
            results[kind] = result
            if result.ok { texts[kind] = store.places[kind]?.address ?? "" }
            busy = nil
            if result.ok { await store.askForLocation() }
        }
    }
}
