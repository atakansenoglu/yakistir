import SwiftUI
import SwiftData

/// Style card: what she likes and avoids. Sent as text with outfit requests.
struct StyleCardView: View {
    @Bindable var profile: Profile
    @Environment(\.theme) private var theme

    var body: some View {
        Form {
            Section {
                colorPicker(\.likedColors, other: \.dislikedColors)
            } header: {
                Text("Sevdiğin renkler")
            }
            .listRowBackground(theme.surface)

            Section {
                colorPicker(\.dislikedColors, other: \.likedColors)
            } header: {
                Text("Sevmediğin renkler")
            } footer: {
                Text("Bu renkler kombinlerde ana renk olarak kullanılmaz.")
            }
            .listRowBackground(theme.surface)

            Section {
                FlowLayout {
                    ForEach(StyleTag.allCases) { s in
                        Chip(title: s.displayName, selected: profile.styleTags.contains(s.rawValue)) { toggleStyle(s.rawValue) }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Tarzın (en fazla 3)")
            }
            .listRowBackground(theme.surface)

            Section {
                TextField("ör. crop, dar paça, çok kısa etek", text: $profile.avoidNote)
            } header: {
                Text("Kaçındığın kesimler")
            } footer: {
                Text("Virgülle ayır.")
            }
            .listRowBackground(theme.surface)

            Section {
                Picker("Ten alt tonu", selection: $profile.undertone) {
                    Text("Bilmiyorum").tag(Undertone?.none)
                    ForEach(Undertone.allCases) { Text($0.displayName).tag(Optional($0)) }
                }
            } footer: {
                Text("Bilekteki damarlar yeşilimsi görünüyorsa sıcak, mavimsi görünüyorsa soğuk, ikisi arasıysa nötr.")
            }
            .listRowBackground(theme.surface)
        }
        .themedScreen()
        .navigationTitle("Stil kartı")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func colorPicker(_ keyPath: ReferenceWritableKeyPath<Profile, [String]>,
                             other: ReferenceWritableKeyPath<Profile, [String]>) -> some View {
        FlowLayout {
            ForEach(ColorName.palette, id: \.key) { c in
                Chip(title: c.tr, selected: profile[keyPath: keyPath].contains(c.key), swatch: c.hex) {
                    var list = profile[keyPath: keyPath]
                    if let i = list.firstIndex(of: c.key) { list.remove(at: i) } else { list.append(c.key) }
                    profile[keyPath: keyPath] = list
                    profile[keyPath: other].removeAll { $0 == c.key }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func toggleStyle(_ key: String) {
        if let i = profile.styleTags.firstIndex(of: key) {
            profile.styleTags.remove(at: i)
        } else if profile.styleTags.count < 3 {
            profile.styleTags.append(key)
        }
    }
}
