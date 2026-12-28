import UIKit

/// Presents the system Files picker straight from UIKit, so it slides up as the normal system
/// modal. (Embedding it in a SwiftUI sheet nests one modal inside another and looks clumsy.)
/// It hands the app its own *copy* of each chosen file (asCopy: true). Unlike SwiftUI's
/// fileImporter it does not open files in place, so it needs no security-scoped access
/// to the original, which can fail for re-signed apps.
@MainActor
final class DocumentPicker: NSObject, UIDocumentPickerDelegate {
    /// Keeps the delegate alive while the picker is on screen.
    private static var current: DocumentPicker?

    private let onPick: ([URL]) -> Void

    private init(onPick: @escaping ([URL]) -> Void) { self.onPick = onPick }

    static func present(onPick: @escaping ([URL]) -> Void) {
        guard let top = topViewController() else { return }
        let presenter = DocumentPicker(onPick: onPick)
        current = presenter
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = presenter
        top.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        Self.current = nil
        onPick(urls)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        Self.current = nil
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
