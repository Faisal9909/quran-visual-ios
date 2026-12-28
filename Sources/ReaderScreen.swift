import SwiftUI

struct ReaderScreen: View {
    static let sheetFraction: CGFloat = 0.46

    @StateObject private var model: ReaderModel
    @AppStorage("quranFontSize") private var fontSize = QuranFont.defaultSize
    @State private var detent = PresentationDetent.fraction(ReaderScreen.sheetFraction)
    private let openSurah: (Int) -> Void

    init(n: Int, section: Int?, ayah: Int?, openSurah: @escaping (Int) -> Void) {
        _model = StateObject(wrappedValue: ReaderModel(surah: Library.surah(n), section: section, ayah: ayah))
        self.openSurah = openSurah
    }

    var body: some View {
        VStack(spacing: 0) {
            let refs = model.referents
            if !refs.isEmpty { legend(refs) }
            AyahList(model: model, fontSize: fontSize, openSurah: openSurah)
                .ignoresSafeArea(edges: .bottom)
        }
        .background(Color.bg)
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("تكبير الخط", systemImage: "plus") { fontSize = min(fontSize + 2, QuranFont.sizes.upperBound) }
                        .disabled(fontSize >= QuranFont.sizes.upperBound)
                    Button("تصغير الخط", systemImage: "minus") { fontSize = max(fontSize - 2, QuranFont.sizes.lowerBound) }
                        .disabled(fontSize <= QuranFont.sizes.lowerBound)
                } label: {
                    Image(systemName: "textformat.size")
                }
                .menuActionDismissBehavior(.disabled)
                .accessibilityLabel("حجم الخط")
            }
        }
        .sheet(isPresented: Binding(get: { model.sheet != nil }, set: { if !$0 { model.closeSheet() } })) {
            SheetContent(model: model)
                .environment(\.layoutDirection, .rightToLeft)
                .presentationDetents([.fraction(Self.sheetFraction), .large], selection: $detent)
                .presentationBackgroundInteraction(.enabled(upThrough: .fraction(Self.sheetFraction)))
                .presentationContentInteraction(.scrolls)
                .presentationBackground(Color.surface)
        }
        .onDisappear { model.closeSheet() }
        .onAppear(perform: openFromLaunchArguments)
    }

    private func legend(_ refs: [(key: String, count: Int)]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(refs, id: \.key) { r in
                    let info = model.surah.refs[r.key], on = model.filter == r.key, c = Color.ref(info?.c)
                    Button { model.toggle(filter: r.key) } label: {
                        Text((info?.n ?? "") + " " + ar(r.count))
                            .font(.footnote)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .foregroundStyle(on ? Color.bg : c)
                            .background(on ? c : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(c, lineWidth: 1.5))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .bottom) { Color.hairline.frame(height: 1) }
    }

    /// فتح موضع بعينه في لقطات الفحص: ‎-openSheet tafsir:9 أو pronoun:18:0
    private func openFromLaunchArguments() {
        #if DEBUG
        guard let a = UserDefaults.standard.string(forKey: "openSheet")?.split(separator: ":") else { return }
        let n = a.dropFirst().compactMap { Int($0) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            if a[0] == "tafsir", n.count == 1 { model.openTafsir(n[0]) }
            if a[0] == "pronoun", n.count == 2 { model.openPronoun(n[0], n[1]) }
        }
        #endif
    }
}

// MARK: - صفوف القراءة

struct ReaderNote: View {
    let surah: Surah
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(surah.tafsir != nil ? "المس الآية لتقرأ شرحها." : "لم يُضف شرح هذه السورة بعد.")
            if surah.pronouns != nil {
                Text("القوس تحت الضمير، والسهم إلى مرجعه. الخط المتقطع يعني تعدد الأقوال. المس الضمير لترى بيانه ومصدره.")
            } else if surah.noPronouns {
                Text("لا ضمائر بارزة في هذه السورة، فلا أسهم فيها.")
            } else {
                Text("لم تُضف أسهم الضمائر في هذه السورة بعد.")
            }
        }
        .font(.footnote)
        .foregroundStyle(Color.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("reader-note")
    }
}

struct QuranLine: View {
    let text: String
    let size: CGFloat
    var body: some View {
        Text(text)
            .font(.custom(QuranFont.name, fixedSize: size))
            .foregroundStyle(Color.ink)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}

struct SubHeader: View {
    let sub: SubSection
    let sources: [Source]
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(sub.t).font(.headline).foregroundStyle(Color.ink)
            SourceLinks(ids: sub.src, sources: sources)
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ReaderFooter: View {
    @ObservedObject var model: ReaderModel
    let openSurah: (Int) -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            if let i = model.section, let all = model.surah.sections, i > 0 {
                Button("السابق: " + all[i - 1].t) { model.open(section: i - 1) }
            } else if model.surah.n > 1 {
                Button("سورة " + Library.index[model.surah.n - 2].name) { openSurah(model.surah.n - 1) }
            }
            Spacer()
            if let i = model.section, let all = model.surah.sections, i < all.count - 1 {
                Button("التالي: " + all[i + 1].t) { model.open(section: i + 1) }.multilineTextAlignment(.trailing)
            } else if model.surah.n < 114 {
                Button("سورة " + Library.index[model.surah.n].name) { openSurah(model.surah.n + 1) }
            }
        }
        .font(.body.weight(.medium))
        .tint(Color.brand)
        .buttonStyle(.borderless)
        .padding(.vertical, 20)
    }
}

/// روابط المصادر، ويُذكر اسم الكتاب مرة إن تتابعت صفحاته.
struct SourceLinks: View {
    let ids: [Int]
    let sources: [Source]
    var prefix = ""

    var body: some View {
        if !ids.isEmpty {
            Text(text).font(.caption).foregroundStyle(Color.muted).tint(Color.muted)
        }
    }

    private var text: AttributedString {
        var out = AttributedString(prefix), last = ""
        for (n, i) in ids.enumerated() {
            let s = sources[i]
            if n > 0 { out += AttributedString("، ") }
            var a = AttributedString((s.b == last ? "" : s.b + "، ") + ar(s.p))
            a.link = URL(string: s.u)
            a.underlineStyle = .single
            out += a
            last = s.b
        }
        return out
    }
}
