import SwiftUI

struct SheetContent: View {
    @ObservedObject var model: ReaderModel
    var body: some View {
        switch model.sheet {
        case .tafsir(let v): TafsirSheet(model: model, v: v).id("t\(v)")
        case .pronoun(let v, let i): PronounSheet(model: model, v: v, i: i).id("p\(v)-\(i)")
        case .referent(let r, let v): ReferentSheet(model: model, ref: r, v: v)
        case nil: Color.clear
        }
    }
}

private struct SheetFrame<Content: View>: View {
    let title: String
    var previous: (label: String, action: (() -> Void)?)?
    var next: (label: String, action: (() -> Void)?)?
    let close: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                if let previous { button(previous.label, previous.action) }
                Spacer(minLength: 0)
                Text(title).font(.headline).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let next { button(next.label, next.action) }
                button("إغلاق", close)
            }
            .lineLimit(1)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 12).padding(.top, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 28)
            }
        }
    }

    private func button(_ t: String, _ action: (() -> Void)?) -> some View {
        Button(t) { action?() }
            .font(.body.weight(.medium)).tint(Color.brand)
            .frame(minWidth: 44, minHeight: 44)
            .disabled(action == nil)
    }
}

private struct TextLink: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View {
        Button(action: action) { Text(title).underline().multilineTextAlignment(.leading).frame(minHeight: 44) }
            .buttonStyle(.plain).foregroundStyle(Color.brand).font(.body.weight(.medium))
    }
}

// MARK: - شرح الآية

private struct TafsirSheet: View {
    @ObservedObject var model: ReaderModel
    let v: Int
    @State private var expanded: Set<Int> = []

    var body: some View {
        let count = model.surah.ayat.count, blocks = model.surah.explanation(for: v)
        SheetFrame(title: "الآية " + ar(v),
                   previous: ("السابقة", v > 1 ? { model.openTafsir(v - 1) } : nil),
                   next: ("التالية", v < count ? { model.openTafsir(v + 1) } : nil),
                   close: model.closeSheet) {
            if blocks.isEmpty {
                Text("لم يُضف شرح هذه السورة بعد.").foregroundStyle(Color.muted).padding(.top, 8)
            }
            ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in
                if b.shared {
                    Text("شرحها السعدي مع الآيات " + ayahRange(b.a, b.b) + ":").font(.footnote).foregroundStyle(Color.muted)
                }
                Paragraphs(list: b.own, sources: model.surah.sources)
                if let full = b.full {
                    let open = expanded.contains(i)
                    TextLink(open ? "إخفاء الشرح الكامل"
                             : (b.a == b.b ? "الشرح الكامل للآية " : "الشرح الكامل للآيات ") + ayahRange(b.a, b.b)) {
                        if open { expanded.remove(i) } else { expanded.insert(i) }
                    }
                    if open {
                        Divider()
                        Paragraphs(list: full, sources: model.surah.sources)
                    }
                }
            }
        }
    }
}

private struct Paragraphs: View {
    let list: [TafsirParagraph]
    let sources: [Source]
    var body: some View {
        ForEach(Array(list.enumerated()), id: \.offset) { i, p in
            Text(Self.styled(p.t)).font(.body).lineSpacing(7).foregroundStyle(Color.ink).textSelection(.enabled)
            if i == list.count - 1 || list[i + 1].s != p.s {
                SourceLinks(ids: [p.s], sources: sources).padding(.bottom, 8)
            }
        }
    }

    /// ما بين القوسين { } اقتباس قرآني في كتاب السعدي.
    static func styled(_ s: String) -> AttributedString {
        var out = AttributedString()
        var rest = Substring(s)
        while let o = rest.firstIndex(of: "{"), let c = rest[o...].firstIndex(of: "}") {
            out += AttributedString(String(rest[..<o]))
            var q = AttributedString("﴿" + rest[rest.index(after: o)..<c] + "﴾")
            q.foregroundColor = Color.brand
            out += q
            rest = rest[rest.index(after: c)...]
        }
        return out + AttributedString(String(rest))
    }
}

// MARK: - بيان الضمير

private struct PronounSheet: View {
    @ObservedObject var model: ReaderModel
    let v: Int, i: Int

    var body: some View {
        let s = model.surah, p = s.pronouns(in: v)[i], all = model.pronounList
        let at = all.firstIndex { $0.v == v && $0.i == i } ?? 0
        SheetFrame(title: ar(at + 1) + " من " + ar(all.count),
                   previous: ("السابق", at > 0 ? { model.openPronoun(all[at - 1].v, all[at - 1].i) } : nil),
                   next: ("التالي", at < all.count - 1 ? { model.openPronoun(all[at + 1].v, all[at + 1].i) } : nil),
                   close: model.closeSheet) {
            HStack(spacing: 14) {
                Text(coreWord(s.words(v)[p.w])).font(.custom(QuranFont.name, size: 28, relativeTo: .title)).foregroundStyle(Color.ink)
                Text("الضمير «\(p.t)»، الآية \(ar(v))").font(.footnote).foregroundStyle(Color.muted)
            }
            if p.ops.isEmpty {
                heading("يعود إلى " + (s.refs[p.r[0]]?.n ?? ""), color: Color.ref(s.refs[p.r[0]]?.c))
                if !p.n.isEmpty { Text(p.n) }
                MentionLink(model: model, ref: p.r[0], v: v, w: p.w)
                SourceLinks(ids: p.src, sources: s.sources)
            } else {
                if p.r.count == 1 {
                    heading("يعود إلى " + (s.refs[p.r[0]]?.n ?? ""), color: Color.ref(s.refs[p.r[0]]?.c))
                } else {
                    heading("اختلف المفسرون في مرجعه", color: Color.ink)
                }
                if !p.n.isEmpty { Text(p.n) }
                ForEach(Array(p.ops.enumerated()), id: \.offset) { _, o in
                    Divider()
                    Text(o.t).fontWeight(.semibold).foregroundStyle(Color.ref(s.refs[o.r ?? p.r[0]]?.c))
                    SourceLinks(ids: o.src, sources: s.sources)
                }
            }
            if s.tafsir != nil { TextLink("شرح الآية " + ar(v)) { model.openTafsir(v) } }
        }
    }

    private func heading(_ t: String, color: Color) -> some View {
        Text(t).font(.title3.weight(.semibold)).foregroundStyle(color)
    }
}

private struct MentionLink: View {
    let model: ReaderModel
    let ref: String
    let v: Int
    var w = Int.max
    var body: some View {
        if let m = model.surah.nearestMention(ref, verse: v, word: w) {
            TextLink("أقرب ذكر له: \(coreWord(model.surah.words(m[0])[m[1]])) (الآية \(ar(m[0])))") { model.jump(to: m, ref: ref) }
        } else {
            Text("مفهوم من المقام، ولم يُذكر باسمه في هذا المقطع.").font(.footnote).foregroundStyle(Color.muted)
        }
    }
}

private struct ReferentSheet: View {
    @ObservedObject var model: ReaderModel
    let ref: String
    let v: Int
    var body: some View {
        SheetFrame(title: model.surah.refs[ref]?.n ?? "", close: model.closeSheet) {
            Text("ظاهر الآن ضمائر هذا المرجع وحده.")
            MentionLink(model: model, ref: ref, v: v)
        }
    }
}
