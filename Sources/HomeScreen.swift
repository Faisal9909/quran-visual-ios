import SwiftUI

struct HomeScreen: View {
    let open: (Route) -> Void
    let resume: (ReadingPosition) -> Void
    @AppStorage(ReadingPosition.key) private var last = ""
    @State private var query = ""

    var body: some View {
        List {
            if query.isEmpty {
                if let p = ReadingPosition(last) {
                    Button { resume(p) } label: {
                        Label("تابع من سورة \(Library.index[p.surah - 1].name)، الآية \(ar(p.ayah))", systemImage: "bookmark.fill")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityIdentifier("resume")
                    .listRowBackground(Color.surface)
                }
                section("سور مكتملة بالأسهم والشرح", Library.index.filter(\.complete), prefix: "done")
                section("المصحف كاملًا", Library.index, prefix: "surah",
                        note: "النص كامل في كل السور ويعمل دون إنترنت. الأسهم والشرح يضافان سورة بعد سورة.")
                Section {
                    Button("المصادر والتراخيص") { open(.about) }.listRowBackground(Color.surface)
                }
            } else {
                section(nil, Library.index.filter { Self.plain($0.name).contains(Self.plain(query)) }, prefix: "surah")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.bg)
        .navigationTitle("القرآن بصريًا")
        .searchable(text: $query, prompt: "اسم السورة")
    }

    private func section(_ title: String?, _ list: [SurahInfo], prefix: String, note: String? = nil) -> some View {
        Section {
            ForEach(list) { s in
                Button { open(.surah(s.n)) } label: { row(s) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("\(prefix)-\(s.n)")
                    .listRowBackground(Color.surface)
            }
        } header: {
            if let title {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(Color.ink)
                    if let note { Text(note).font(.footnote).foregroundStyle(Color.muted) }
                }
                .textCase(nil)
            }
        }
    }

    private func row(_ s: SurahInfo) -> some View {
        HStack(spacing: 12) {
            Text(ar(s.n)).font(.subheadline).foregroundStyle(Color.muted).frame(minWidth: 30, alignment: .leading)
            Text(s.name).font(.title3.weight(.medium)).foregroundStyle(Color.ink)
            Spacer()
            Text(status(s)).font(.footnote).foregroundStyle(s.complete ? Color.brand : Color.muted)
        }
        .frame(minHeight: 36)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func status(_ s: SurahInfo) -> String {
        if s.tafsir && s.pronouns { return "أسهم وشرح" }
        if s.tafsir { return "شرح" }
        return ar(s.count) + (s.count < 11 ? " آيات" : " آية")
    }

    static func plain(_ s: String) -> String {
        var t = s.applyingTransform(.stripDiacritics, reverse: false) ?? s
        for (a, b) in [("أ", "ا"), ("إ", "ا"), ("آ", "ا"), ("ة", "ه"), ("ى", "ي"), ("ئ", "ي"), ("ؤ", "و"), ("سورة ", ""), ("سوره ", "")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        return t.trimmingCharacters(in: .whitespaces)
    }
}
