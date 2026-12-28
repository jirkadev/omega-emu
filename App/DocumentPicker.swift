import OSLog
import UIKit

/// Presents the system Files picker straight from UIKit, so it slides up as the normal system
/// modal. (Embedding it in a SwiftUI sheet nests one modal inside another and looks clumsy.)
///
/// iOS decides where the picker opens, unless the user chose an import folder in Settings.
/// That folder is kept as a bookmark, because iOS gives apps no path for places like Downloads.
/// Chosen files arrive as temporary copies (asCopy: true), which the caller deletes.
@MainActor
final class DocumentPicker: NSObject, UIDocumentPickerDelegate {
    private enum Mode { case folder, files }

    /// Keeps the delegate alive while the picker is on screen.
    private static var current: DocumentPicker?
    private static let bookmarkKey = "importFolderBookmark"
    private static let log = Logger(subsystem: "omega-emu", category: "import")

    private let mode: Mode
    private let onPick: ([URL]) -> Void
    /// The import folder, with access held for as long as the picker is open.
    private var openFolder: URL?

    private init(mode: Mode, onPick: @escaping ([URL]) -> Void) {
        self.mode = mode
        self.onPick = onPick
    }

    /// Picks files to import.
    static func present(onPick: @escaping ([URL]) -> Void) {
        show(.files, onPick: onPick)
    }

    /// Asks for the import folder. Calls `then` once it is saved, unless cancelled.
    static func chooseFolder(then: @escaping () -> Void) {
        show(.folder) { _ in then() }
    }

    static var importFolderName: String? { importFolder()?.lastPathComponent }

    private static func show(_ mode: Mode, onPick: @escaping ([URL]) -> Void) {
        guard let top = topViewController() else { return }
        let presenter = DocumentPicker(mode: mode, onPick: onPick)
        let picker: UIDocumentPickerViewController
        switch mode {
        case .folder:
            picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        case .files:
            picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
            picker.allowsMultipleSelection = true
            if let folder = importFolder() {
                if folder.startAccessingSecurityScopedResource() {
                    presenter.openFolder = folder
                } else {
                    log.error("No access to the import folder")
                }
                picker.directoryURL = folder
            }
        }
        picker.modalPresentationStyle = .formSheet
        picker.delegate = presenter
        current = presenter
        top.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        finish()
        switch mode {
        case .files:
            onPick(urls)
        case .folder:
            guard let folder = urls.first else { return }
            Self.remember(folder)
            onPick(urls)
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish() }

    private func finish() {
        openFolder?.stopAccessingSecurityScopedResource()
        openFolder = nil
        Self.current = nil
    }

    private static func remember(_ folder: URL) {
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        do {
            UserDefaults.standard.set(try folder.bookmarkData(), forKey: bookmarkKey)
        } catch {
            log.error("Can't remember the import folder: \(error)")
        }
    }

    private static func importFolder() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        guard let folder = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) else { return nil }
        if stale { remember(folder) }
        return folder
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}
