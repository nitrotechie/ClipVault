import SwiftUI
import AppKit

enum PanelLayout {
    static let width: CGFloat = 420
    static let height: CGFloat = 560
    static let cornerRadius: CGFloat = 14
}

/// Blurred, window-behind material used as the panel background.
struct PanelBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = PanelLayout.cornerRadius
        view.layer?.masksToBounds = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = .popover
        nsView.blendingMode = .behindWindow
        nsView.state = .active
    }
}
