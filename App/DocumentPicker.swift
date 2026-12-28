import OSLog
import UIKit

/// Presents the system Files picker straight from UIKit, so it slides up as the normal system
/// modal. (Embedding it in a SwiftUI sheet nests one modal inside another and looks clumsy.)
///
/// Left alone, the picker opens in Omega's own folder. iOS gives apps no path for Downloads, so
/// the first import asks for a folder and keeps a bookmark to it; the picker then opens there.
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

    /// Picks files to import, asking for the import folder first if none is remembered.
    static func present(onPick: @escaping ([URL]) -> Void) {
        show(importFolder() == nil ? .folder : .files, onPick: onPick)
    }

    /// Asks for a new import folder, then picks files from it.
    static func changeFolder(onPick: @escaping ([URL]) -> Void) {
        show(.folder, onPick: onPick)
    }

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
            guard let folder = urls.first, Self.remember(folder) else { return }
            Task {
                // The next picker can only be presented once this one is gone.
                while controller.presentingViewController != nil {
                    try? await Task.sleep(for: .milliseconds(50))
                }
                Self.show(.files, onPick: onPick)
            }
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish() }

    private func finish() {
        openFolder?.stopAccessingSecurityScopedResource()
        openFolder = nil
        Self.current = nil
    }

    private static func remember(_ folder: URL) -> Bool {
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        do {
            UserDefaults.standard.set(try folder.bookmarkData(), forKey: bookmarkKey)
            return true
        } catch {
            log.error("Can't remember the import folder: \(error)")
            return false
        }
    }

    private static func importFolder() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        guard let folder = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) else { return nil }
        if stale { _ = remember(folder) }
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
