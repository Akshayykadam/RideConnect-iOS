import UIKit
import Social
import UniformTypeIdentifiers

class ShareViewController: UIViewController {
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        view.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        
        guard let inputItems = extensionContext?.inputItems as? [NSExtensionItem] else {
            self.done()
            return
        }
        
        let dispatchGroup = DispatchGroup()
        var extractedLocationText: String?
        
        for item in inputItems {
            guard let attachments = item.attachments else { continue }
            for provider in attachments {
                // 1. Try URL identifier first
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    dispatchGroup.enter()
                    provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { (result, error) in
                        defer { dispatchGroup.leave() }
                        if let url = result as? URL {
                            extractedLocationText = url.absoluteString
                        } else if let url = result as? NSURL {
                            extractedLocationText = url.absoluteString
                        } else if let str = result as? String {
                            extractedLocationText = str
                        }
                    }
                }
                // 2. Try plain text identifier
                else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) || provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
                    dispatchGroup.enter()
                    provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { (result, error) in
                        defer { dispatchGroup.leave() }
                        if extractedLocationText == nil {
                            if let str = result as? String {
                                extractedLocationText = str
                            } else if let url = result as? URL {
                                extractedLocationText = url.absoluteString
                            } else if let url = result as? NSURL {
                                extractedLocationText = url.absoluteString
                            }
                        }
                    }
                }
            }
        }
        
        dispatchGroup.notify(queue: .main) { [weak self] in
            if let locationText = extractedLocationText, !locationText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                self?.openMainApp(with: locationText)
            } else {
                self?.done()
            }
        }
    }
    
    private func openMainApp(with sharedText: String) {
        // Save to UserDefaults as fallback storage so RideConnect picks it up when foregrounded
        let defaults = UserDefaults(suiteName: "group.com.akshayysk.rideconnect") ?? UserDefaults.standard
        defaults.set(sharedText, forKey: "pendingSharedLocation")
        defaults.synchronize()
        
        guard let encoded = sharedText.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let deepLink = URL(string: "ktmnav://share?url=\(encoded)") else {
            done()
            return
        }
        
        DispatchQueue.main.async {
            var responder: UIResponder? = self
            let selector = sel_registerName("openURL:")
            while let r = responder {
                if r.responds(to: selector) {
                    r.perform(selector, with: deepLink)
                    self.done()
                    return
                }
                responder = r.next
            }
            
            // Selector fallback on extension context
            let contextSelector = sel_registerName("openURL:completionHandler:")
            if let context = self.extensionContext, context.responds(to: contextSelector) {
                context.perform(contextSelector, with: deepLink, with: nil)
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
