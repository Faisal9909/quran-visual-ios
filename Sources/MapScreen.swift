import SwiftUI

/// خريطة موضوعات السورة: المحور، ثم المقاطع، ثم موضوعاتها.
struct MapScreen: View {
    let surah: Surah
    let open: (_ section: Int?, _ ayah: Int?) -> Void
    @State private var expanded: Set<Int> = [0]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let t = surah.theme {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t.t).font(.title3.weight(.semibold))
                        Text(t.n)
                        SourceLinks(ids: t.src, sources: surah.sources)
                    }
                }
                let sections = surah.sections ?? []
                strip(sections)
                Text("عدد المقاطع \(ar(sections.count))، وعدد الآيات \(ar(surah.ayat.count)). طول كل قطعة بعدد آياتها. المس مقطعًا لترى موضوعاته.")
                    .font(.footnote).foregroundStyle(Color.muted)
                VStack(spacing: 0) {
                    ForEach(sections.indices, id: \.self) { i in
                        row(i, sections[i])
                        if i < sections.count - 1 { Divider() }
                    }
                }
            }
            .foregroundStyle(Color.ink)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.bg)
        .navigationTitle(surah.title)
        .navigationBarTitleDisplayMode(.large)
    }

    private func strip(_ sections: [SurahSection]) -> some View {
        GeometryReader { g in
            let free = g.size.width - CGFloat(sections.count - 1) * 3
            HStack(spacing: 3) {
                ForEach(sections.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3).fill(Color.brand)
                        .frame(width: max(2, free * CGFloat(sections[i].b - sections[i].a + 1) / CGFloat(surah.ayat.count)))
                }
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }

    private func row(_ i: Int, _ s: SurahSection) -> some View {
        DisclosureGroup(isExpanded: Binding(get: { expanded.contains(i) },
                                            set: { if $0 { expanded.insert(i) } else { expanded.remove(i) } })) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(s.subs.indices, id: \.self) { k in
                    Button { open(nil, s.subs[k].a) } label: {
                        HStack(alignment: .firstTextBaseline) {
                            Text(s.subs[k].t).multilineTextAlignment(.leading)
                            Spacer(minLength: 12)
                            Text(ayahRange(s.subs[k].a, s.subs[k].b)).foregroundStyle(Color.brand)
                        }
                        .font(.callout).foregroundStyle(Color.ink)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Button("افتح المقطع") { open(i, nil) }
                    .font(.body.weight(.semibold))
                    .buttonStyle(.borderedProminent).tint(Color.brand).foregroundStyle(Color.onBrand)
                    .controlSize(.large)
                    .padding(.vertical, 8)
                    .accessibilityIdentifier("open-section-\(i)")
                SourceLinks(ids: s.src, sources: surah.sources, prefix: "العنوان: ")
                if !s.n.isEmpty { Text(s.n).font(.caption).foregroundStyle(Color.muted).padding(.top, 6) }
                SourceLinks(ids: s.nsrc, sources: surah.sources)
            }
            .padding(.leading, 14).padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.t).font(.headline).multilineTextAlignment(.leading)
                    if !s.tag.isEmpty { Text(s.tag).font(.footnote).foregroundStyle(Color.muted) }
                }
                Spacer(minLength: 12)
                Text(ayahRange(s.a, s.b)).font(.subheadline).foregroundStyle(Color.muted)
            }
            .foregroundStyle(Color.ink)
            .frame(minHeight: 52)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("section-\(i)")
        }
        .tint(Color.brand)
    }
}
