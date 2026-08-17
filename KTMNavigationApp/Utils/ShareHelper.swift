import UIKit

public enum ShareHelper {
    /// Universally presents the native iOS UIActivityViewController on the topmost view controller.
    @MainActor
    public static func share(text: String, subject: String? = "Join KTM Squad Ride", from sourceView: UIView? = nil) {
        guard let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              let keyWindow = windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first,
              let rootVC = keyWindow.rootViewController else {
            return
        }
        
        var topVC = rootVC
        while let presented = topVC.presentedViewController {
            topVC = presented
        }
        
        let activityVC = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        if let sub = subject {
            activityVC.setValue(sub, forKey: "subject")
        }
        
        if let popover = activityVC.popoverPresentationController {
            if let source = sourceView {
                popover.sourceView = source
                popover.sourceRect = source.bounds
            } else {
                popover.sourceView = topVC.view
                popover.sourceRect = CGRect(x: topVC.view.bounds.midX, y: topVC.view.bounds.midY, width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
        }
        
        topVC.present(activityVC, animated: true, completion: nil)
    }
}
