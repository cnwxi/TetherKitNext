import AppKit
import Observation
import SwiftUI

@MainActor
final class MenuBarStatusItemController: NSObject, NSWindowDelegate {
    private static let appName = "TetherKitNext"
    private let model: AppModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var panel: StatusPanel?
    private var displayedSymbol: String?

    init(model: AppModel) {
        self.model = model
        super.init()
        if let button = item.button {
            configureInteraction(button)
            button.imagePosition = .imageLeading
            button.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
            button.toolTip = Self.appName
            button.setAccessibilityLabel(Self.appName)
        }
        refreshAndObserve()
    }

    private func configureInteraction(_ button: NSStatusBarButton) {
        #if compiler(>=6.4)
        if #available(macOS 27, *) {
            item.expandedInterfaceDelegate = self
            return
        }
        #endif
        button.target = self
        button.action = #selector(togglePanel)
    }

    @objc private func togglePanel() {
        if let panel {
            panel.close()
            return
        }
        showPanel()
        item.button?.highlight(panel != nil)
    }

    private func showPanel() {
        guard let anchor = item.button?.window, let screen = anchor.screen else { return }

        // The panel needs keyboard focus even when another app remains frontmost.
        let panel = StatusPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .fullSizeContentView],
                                backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.delegate = self
        self.panel = panel

        model.menuPanelDidAppear()
        let content = MenuBarPanel(model: model) { [weak panel] in panel?.close() }
        let host = NSHostingView(rootView: content.panelSurface)
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        let x = min(max(anchor.frame.minX, screen.frame.minX),
                    screen.frame.maxX - panel.frame.width)
        panel.setFrameTopLeftPoint(NSPoint(x: x, y: anchor.frame.minY - 2))
        panel.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        panel?.close()
    }

    func windowWillClose(_ notification: Notification) {
        panel?.delegate = nil
        panel = nil
        model.menuPanelDidDisappear()
        #if compiler(>=6.4)
        if #available(macOS 27, *) {
            item.expandedInterfaceSession?.cancel()
            return
        }
        #endif
        item.button?.highlight(false)
    }

    private func refreshAndObserve() {
        let (symbol, title) = withObservationTracking {
            (model.menuBar.symbol, model.menuBar.speedText ?? "")
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.refreshAndObserve() }
        }
        guard let button = item.button else { return }
        if displayedSymbol != symbol {
            displayedSymbol = symbol
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: Self.appName)
        }
        if button.title != title { button.title = title }
    }
}

#if compiler(>=6.4)
@available(macOS 27, *)
extension MenuBarStatusItemController: @MainActor NSStatusItemExpandedInterfaceDelegate {
    func statusItem(_ statusItem: NSStatusItem, didBegin session: NSStatusItemExpandedInterfaceSession) {
        showPanel()
        if panel == nil { session.cancel() }
    }

    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
        panel?.close()
    }
}
#endif

private final class StatusPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        close()
    }
}

private extension MenuBarPanel {
    @ViewBuilder var panelSurface: some View {
        // The window shadow follows the rendered alpha, including any glass outside the corners.
        if #available(macOS 26, *) {
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            self.glassEffect(.regular, in: shape).clipShape(shape)
        } else {
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            self.background(.regularMaterial, in: shape).clipShape(shape)
        }
    }
}
