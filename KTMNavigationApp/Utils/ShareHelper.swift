import UIKit
import CoreImage

public enum ShareHelper {
    
    /// Generates a high-resolution, branded shareable KTM Squad card image with QR code and squad code.
    public static func generateBrandedQrCard(code: String, squadName: String = "KTM Squad Ride") -> UIImage? {
        let width: CGFloat = 800
        let height: CGFloat = 1000
        let size = CGSize(width: width, height: height)
        
        // 1. Generate base QR image
        let data = Data(code.utf8)
        let filter = CIFilter.qrCodeGenerator()
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("Q", forKey: "inputCorrectionLevel")
        
        guard let outputCI = filter.outputImage else { return nil }
        let scale = 12.0
        let scaledCI = outputCI.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let ciContext = CIContext()
        guard let cgQR = ciContext.createCGImage(scaledCI, from: scaledCI.extent) else { return nil }
        let rawQRImage = UIImage(cgImage: cgQR)
        
        // 2. Render Card with UIGraphicsImageRenderer
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cgContext = ctx.cgContext
            
            // Background (#121316)
            let bgColor = UIColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1.0)
            bgColor.setFill()
            cgContext.fill(CGRect(origin: .zero, size: size))
            
            // Outer Orange Border
            let orangeColor = UIColor(red: 1.0, green: 0.40, blue: 0.0, alpha: 1.0)
            let borderRect = CGRect(x: 16, y: 16, width: width - 32, height: height - 32)
            let borderPath = UIBezierPath(roundedRect: borderRect, cornerRadius: 28)
            orangeColor.setStroke()
            borderPath.lineWidth = 6
            borderPath.stroke()
            
            // Header Text: "KTM SQUAD RIDE"
            let titleParagraph = NSMutableParagraphStyle()
            titleParagraph.alignment = .center
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 34, weight: .black),
                .foregroundColor: orangeColor,
                .paragraphStyle: titleParagraph
            ]
            let titleText = "KTM SQUAD RIDE"
            titleText.draw(in: CGRect(x: 20, y: 70, width: width - 40, height: 44), withAttributes: titleAttrs)
            
            // Subtitle: Squad Name
            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 22, weight: .medium),
                .foregroundColor: UIColor(white: 0.8, alpha: 1.0),
                .paragraphStyle: titleParagraph
            ]
            let sanitizedName = squadName.count > 28 ? String(squadName.prefix(25)) + "..." : squadName
            sanitizedName.draw(in: CGRect(x: 20, y: 120, width: width - 40, height: 35), withAttributes: subAttrs)
            
            // White Container Box for QR
            let qrBoxSize: CGFloat = 480
            let qrBoxRect = CGRect(x: (width - qrBoxSize) / 2, y: 175, width: qrBoxSize, height: qrBoxSize)
            let boxPath = UIBezierPath(roundedRect: qrBoxRect, cornerRadius: 24)
            UIColor.white.setFill()
            boxPath.fill()
            
            // Draw QR Code inside white container
            let qrInnerRect = qrBoxRect.insetBy(dx: 20, dy: 20)
            rawQRImage.draw(in: qrInnerRect)
            
            // "SQUAD CODE" Label
            let labelAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 20, weight: .bold),
                .foregroundColor: UIColor(red: 0.53, green: 0.56, blue: 0.60, alpha: 1.0),
                .paragraphStyle: titleParagraph
            ]
            "SQUAD CODE".draw(in: CGRect(x: 20, y: 695, width: width - 40, height: 30), withAttributes: labelAttrs)
            
            // Squad Code Value (Large Orange Monospaced)
            let codeAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 48, weight: .black),
                .foregroundColor: orangeColor,
                .paragraphStyle: titleParagraph
            ]
            code.draw(in: CGRect(x: 20, y: 735, width: width - 40, height: 60), withAttributes: codeAttrs)
            
            // Footer Instructions
            let footerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 20, weight: .regular),
                .foregroundColor: UIColor(red: 0.47, green: 0.50, blue: 0.55, alpha: 1.0),
                .paragraphStyle: titleParagraph
            ]
            "Scan in KTM Navigation App or enter code to join".draw(
                in: CGRect(x: 20, y: 820, width: width - 40, height: 35),
                withAttributes: footerAttrs
            )
        }
    }
    
    /// Universally presents the native iOS UIActivityViewController on the topmost view controller.
    @MainActor
    public static func shareItems(_ items: [Any], subject: String? = "Join KTM Squad Ride", from sourceView: UIView? = nil) {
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
        
        let activityVC = UIActivityViewController(activityItems: items, applicationActivities: nil)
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
    
    /// Convenience helper to share pure text.
    @MainActor
    public static func share(text: String, subject: String? = "Join KTM Squad Ride", from sourceView: UIView? = nil) {
        shareItems([text], subject: subject, from: sourceView)
    }
    
    /// Shares the generated branded QR card image along with the squad code text caption.
    @MainActor
    public static func shareSquad(code: String, squadName: String = "KTM Squad Ride", from sourceView: UIView? = nil) {
        let text = "🏍️ Join my KTM Squad Ride!\n\nSquad Code: \(code)\n\nScan the attached QR code or enter the code in the RideConnect app to join."
        if let qrImage = generateBrandedQrCard(code: code, squadName: squadName) {
            shareItems([qrImage, text], subject: "Join \(squadName) (Code: \(code))", from: sourceView)
        } else {
            share(text: text, subject: "Join \(squadName) (Code: \(code))", from: sourceView)
        }
    }
}

