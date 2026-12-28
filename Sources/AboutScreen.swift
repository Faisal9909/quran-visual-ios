import SwiftUI

struct AboutScreen: View {
    var body: some View {
        List {
            Section("نص القرآن") {
                Text("النص بالرسم العثماني من مشروع Tanzil، منقول حرفيًا دون تغيير.")
                Link("tanzil.net", destination: URL(string: "https://tanzil.net")!)
                Text(Library.surah(1).notice).font(.caption2.monospaced()).environment(\.layoutDirection, .leftToRight)
            }
            Section("الشرح وعود الضمائر") {
                Text("شرح الآيات منقول بنصه من تفسير السعدي «تيسير الكريم الرحمن في تفسير كلام المنان» للشيخ عبد الرحمن بن ناصر السعدي، عن المكتبة الشاملة، ومع كل فقرة رقم صفحتها.")
                Text("العناوين وعود الضمائر من كتب التفسير المذكورة مع كل موضع. تشمل الأسهم الضمائر المكتوبة في اللفظ، ولا تشمل المستترة.")
                Text("المتاح الآن: الشرح في \(ar(count(\.tafsir))) سورة، والأسهم في \(ar(count(\.pronouns))) سور.")
                Link("المكتبة الشاملة", destination: URL(string: "https://shamela.ws")!)
            }
            Section("الخط") {
                Text("Amiri Quran، برخصة SIL Open Font License 1.1.")
                NavigationLink("نص الرخصة") {
                    ScrollView {
                        Text(Self.fontLicense).font(.caption.monospaced()).padding()
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    .navigationTitle("رخصة الخط")
                }
            }
            Section("الخصوصية") {
                Text("لا يجمع التطبيق أي بيانات. يُحفظ موضع القراءة وحجم الخط في جهازك فقط. روابط المصادر تُفتح في المتصفح.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.bg)
        .navigationTitle("المصادر والتراخيص")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func count(_ k: KeyPath<SurahInfo, Bool>) -> Int { Library.index.filter { $0[keyPath: k] }.count }

    private static let fontLicense: String = {
        guard let u = Bundle.main.url(forResource: "OFL", withExtension: "txt") else { return "" }
        return (try? String(contentsOf: u, encoding: .utf8)) ?? ""
    }()
}
