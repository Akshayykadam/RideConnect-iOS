import UIKit
import Social
import UniformTypeIdentifiers

class ShareViewController: UIViewController {
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        view.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        
        guard let extensionItem = extensionContext?.inputItems.first as? NSExtensionItem,
              let attachments = extensionItem.attachments else {
            self.done()
            return
        }
        
        var found = false
        
        for provider in attachments {
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                found = true
                provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { [weak self] (item, error) in
                    if let url = item as? URL {
                        self?.openMainApp(with: url.absoluteString)
                    } else if let urlString = item as? String {
                        self?.openMainApp(with: urlString)
                    } else {
                        self?.done()
                    }
                }
                break
            } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                found = true
                provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { [weak self] (item, error) in
                    if let text = item as? String {
                        self?.openMainApp(with: text)
                    } else {
                        self?.done()
                    }
                }
                break
            }
        }
        
        if !found {
            done()
        }
    }
    
    private func openMainApp(with sharedText: String) {
        guard let encoded = sharedText.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let deepLink = URL(string: "ktmnav://share?url=\(encoded)") else {
            done()
            return
        }
        
        DispatchQueue.main.async {
            var responder: UIResponder? = self
            while responder != nil {
                if let application = responder as? UIApplication {
                    application.open(deepLink, options: [:], completionHandler: { _ in
                        self.done()
                    })
                    return
                }
                responder = responder?.next
            }
            
            // Selector fallback for extension context responder chain
            let selector = sel_registerName("openURL:")
            var contextResponder: UIResponder? = self
            while let r = contextResponder {
                if r.responds(to: selector) {
                    r.perform(selector, with: deepLink)
                    break
                }
                contextResponder = r.next
            }
            self.done()
        }
    }
    
    private func done() {
        DispatchQueue.main.async {
            self.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
        }
    }
}
