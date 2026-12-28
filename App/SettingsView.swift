import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(CoverDownloader.settingKey) private var downloadCovers = true
    @AppStorage(RomLibrary.showUnplayedKey) private var showUnplayed = true
    @State private var folderName = DocumentPicker.importFolderName

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        DocumentPicker.chooseFolder { folderName = DocumentPicker.importFolderName }
                    } label: {
                        LabeledContent("Default import folder", value: folderName ?? "Not set")
                    }
                    .tint(.primary)
                } footer: {
                    Text("Optional. The file picker opens here when you import games.")
                }

                Section {
                    Toggle("Download box art", isOn: $downloadCovers)
                } footer: {
                    Text("Finds covers by game name in the libretro collection (libretro.com and GitHub).")
                }

                Section {
                    Toggle("Mark unplayed games", isOn: $showUnplayed)
                } footer: {
                    Text("Shows a blue dot next to games you haven't played yet.")
                }

                Section {
                    NavigationLink("Delete games") { DeleteGamesView() }
                }

                Section("About") {
                    LabeledContent("Version", value: Self.version)
                    LabeledContent("Built", value: Self.built)
                }

                Section("Licenses") {
                    ForEach(License.all) { license in
                        NavigationLink(license.name) { LicenseView(license: license) }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"

    /// "28.12.2026 21:34", from the timestamp build number (yyyyMMddHHmm) the build scripts set.
    private static let built: String = {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        guard build.count == 12 else { return build }
        let d = Array(build)
        return "\(String(d[6..<8])).\(String(d[4..<6])).\(String(d[0..<4])) \(String(d[8..<10])):\(String(d[10..<12]))"
    }()
}

/// License texts copied into the app by Cores/scripts/embed-core.sh.
private struct License: Identifiable {
    let name: String
    let file: String
    var id: String { file }

    static let all = [
        License(name: "Omega", file: "Omega-LICENSE"),
        License(name: "Genesis Plus GX", file: "GenesisPlusGX-LICENSE"),
        License(name: "LZMA SDK", file: "LZMA-SDK-LICENSE"),
    ]

    /// Split into paragraphs: one very tall Text can fail to draw.
    var paragraphs: [String] {
        guard let url = Bundle.main.url(forResource: file, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return ["License text is missing."] }
        return text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n")
    }
}

private struct LicenseView: View {
    let license: License
    @State private var paragraphs: [String] = []

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(paragraphs.indices, id: \.self) { Text(paragraphs[$0]) }
            }
            .font(.footnote)
            .textSelection(.enabled)
            .padding()
        }
        .navigationTitle(license.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { paragraphs = license.paragraphs }
    }
}
