import UIKit
import UniformTypeIdentifiers

/// "Nudge" in the share menu. Hands the link to the app, which asks who gets it.
final class ShareViewController: UIViewController {
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        Task { @MainActor in
            if let text = await sharedText() { openApp(with: text) }
            extensionContext?.completeRequest(returningItems: nil)
        }
    }

    private func sharedText() async -> String? {
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            let item = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier)
            if let url = item as? URL, !url.isFileURL { return url.absoluteString }
        }
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            let item = try? await p.loadItem(forTypeIdentifier: UTType.plainText.identifier)
            if let text = item as? String { return text }
        }
        return nil
    }

    private func openApp(with text: String) {
        var link = URLComponents()
        link.scheme = "nudge"
        link.host = "share"
        link.queryItems = [URLQueryItem(name: "u", value: String(text.prefix(4000)))]
        // "+" would otherwise be read back as a space.
        link.percentEncodedQuery = link.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = link.url else { return }
        var responder: UIResponder? = self
        while let r = responder {
            if let app = r as? UIApplication {
                app.open(url, options: [:], completionHandler: nil)
                return
            }
            responder = r.next
        }
    }
}
