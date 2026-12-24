import AppKit
import ServiceManagement
import SwiftUI

/// The first run: try the real chevron, see how to choose icons, then offer to open at login.
@MainActor
final class Welcome: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let model = WelcomeModel()
    private let pointer: Pointer
    private let onClose: () -> Void

    init(chevron: @escaping () -> NSRect?, onClose: @escaping () -> Void) {
        pointer = Pointer(model: model, chevron: chevron)
        self.onClose = onClose
        window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: true)
        super.init()
        window.title = "Welcome to Tuck"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.isReleasedWhenClosed = false
        window.level = .floating // without a Dock icon, a window that slips behind others is lost
        window.delegate = self
        window.contentViewController = NSHostingController(rootView: WelcomeView(model: model) { [weak window] in window?.close() })
        window.setContentSize(NSSize(width: 480, height: 380)) // SwiftUI sizes it too late to center
        window.center()
        show()
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func toggled(tucked: Bool) { model.toggled(tucked: tucked) }

    /// The answer may have changed in System Settings.
    func windowDidBecomeKey(_ notification: Notification) { model.login = SMAppService.mainApp.status }
    func windowWillClose(_ notification: Notification) {
        pointer.close()
        onClose()
    }
}

@MainActor @Observable
final class WelcomeModel {
    enum Step { case tryIt, choose, ready }
    var step = Step.tryIt
    var tucked = false
    var login = SMAppService.mainApp.status

    /// Tucking and then revealing with the real chevron finishes the first step.
    func toggled(tucked: Bool) {
        let revealed = self.tucked && !tucked
        self.tucked = tucked
        guard step == .tryIt, revealed else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            if step == .tryIt, !self.tucked { step = .choose }
        }
    }

    func pressLogin() {
        if login == .requiresApproval { return SMAppService.openSystemSettingsLoginItems() }
        do {
            try Settings.setOpensAtLogin(login != .enabled)
        } catch {
            NSAlert(error: error).runModal()
        }
        login = SMAppService.mainApp.status
    }
}

private struct WelcomeView: View {
    let model: WelcomeModel
    let finish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            switch model.step {
            case .tryIt: tryIt.transition(step)
            case .choose: choose.transition(step)
            case .ready: ready.transition(step)
            }
        }
        .frame(width: 480, height: 380)
        .animation(.spring(duration: 0.32, bounce: 0), value: model.step)
        .ignoresSafeArea()
    }

    /// New words rise as old ones lift away.
    private var step: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .offset(y: 8).combined(with: .opacity), removal: .offset(y: -8).combined(with: .opacity))
    }

    private var tryIt: some View {
        page(model.tucked ? "And they’re gone" : "Tuck your icons away",
             model.tucked ? "Click it again to bring them back." : "Click the arrow in your menu bar.") {
            MiniBar(tucked: model.tucked)
        } footer: {
            Button("Skip") { model.step = .choose }.buttonStyle(.plain).foregroundStyle(.secondary)
        }
    }

    private var choose: some View {
        page("Choose what hides", "Hold ⌘ and drag. Anything left of the arrow tucks away.") {
            DragDemo(still: reduceMotion)
        } footer: {
            Button("Continue") { model.step = .ready }.keyboardShortcut(.defaultAction)
        }
    }

    private var ready: some View {
        page("Tuck is ready", "It lives quietly in your menu bar.") {
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    Text(model.login == .enabled ? "Tuck opens when your Mac starts." : "Open Tuck when your Mac starts?")
                    Button(action: model.pressLogin) {
                        switch model.login {
                        case .enabled: Label("Opens at Login", systemImage: "checkmark")
                        case .requiresApproval: Text("Allow in Login Items")
                        default: Text("Open at Login")
                        }
                    }
                }
                Text(note).font(.callout).foregroundStyle(.secondary)
            }
        } footer: {
            Button("Start Using Tuck", action: finish).keyboardShortcut(.defaultAction)
        }
    }

    private var note: String {
        switch model.login {
        case .enabled: "Your menu bar will be tidy before you sit down."
        case .requiresApproval: "macOS wants your OK in System Settings first."
        default: "Otherwise your icons come back after a restart."
        }
    }

    private func page(_ title: String, _ lead: String, @ViewBuilder middle: () -> some View, @ViewBuilder footer: () -> some View) -> some View {
        VStack(spacing: 0) {
            Text(title).font(.system(size: 26, weight: .semibold)).padding(.bottom, 6)
            Text(lead).font(.system(size: 15)).foregroundStyle(.secondary)
            middle().frame(maxHeight: .infinity)
            footer().controlSize(.large)
        }
        .padding(.top, 64)
        .padding(.bottom, 36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A big arrow under the real chevron, for as long as the first step needs it.
@MainActor
private final class Pointer {
    private static let size = NSSize(width: 200, height: 220)
    private let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private var following: Task<Void, Never>?

    init(model: WelcomeModel, chevron: @escaping () -> NSRect?) {
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: PointerView(model: model).frame(width: Self.size.width, height: Self.size.height))
        // The chevron can shift as other icons come and go.
        following = Task { [panel] in
            while !Task.isCancelled, model.step == .tryIt {
                if let frame = chevron() {
                    panel.setFrameOrigin(NSPoint(x: frame.midX - Self.size.width / 2, y: frame.minY - Self.size.height))
                    panel.orderFrontRegardless()
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
            panel.orderOut(nil)
        }
    }

    func close() {
        following?.cancel()
        panel.orderOut(nil)
    }
}

/// Tuck's icon turned upright: the chevron, with dots trailing off below.
private struct PointerView: View {
    let model: WelcomeModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var up = false

    var body: some View {
        VStack(spacing: 0) {
            UpChevron()
                .stroke(style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                .frame(width: 48, height: 24)
                .padding(.bottom, 14)
            ForEach([0.55, 0.35, 0.18], id: \.self) { opacity in
                Circle().frame(width: 8).opacity(opacity).padding(.bottom, 7)
            }
            Text(model.tucked ? "Click again" : "Click here").font(.system(size: 15, weight: .semibold)).padding(.top, 7)
        }
        .padding(.top, 24)
        .padding(.bottom, 18)
        .frame(width: 124)
        .background(Color(nsColor: .windowBackgroundColor), in: .rect(cornerRadius: 30))
        .overlay(RoundedRectangle(cornerRadius: 30).strokeBorder(.quaternary))
        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
        .padding(.top, 6)
        .offset(y: up ? 0 : 10)
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.45).repeatForever()) { up = true }
        }
    }
}

private struct UpChevron: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        }
    }
}

/// A small copy of the menu bar that follows the real one.
private struct MiniBar: View {
    var tucked = false

    var body: some View {
        Bar {
            ForEach(["cloud.fill", "bell.fill", "bolt.fill"], id: \.self) { Glyph(name: $0) }
                .opacity(tucked ? 0 : 1)
                .scaleEffect(tucked ? 0.6 : 1)
                .animation(.easeOut(duration: 0.17), value: tucked)
            Arrow(tucked: tucked)
            Glyph(name: "wifi")
        }
    }
}

/// An icon carried from the right of the arrow to its left, over and over.
private struct DragDemo: View {
    let still: Bool
    @State private var moved = false
    @State private var lifted = false

    var body: some View {
        VStack(spacing: 12) {
            Bar {
                Glyph(name: "cloud.fill")
                Glyph(name: "bell.fill")
                Arrow(tucked: false).offset(x: moved ? Bar<EmptyView>.slot : 0)
                Glyph(name: "bolt.fill").offset(x: moved ? -Bar<EmptyView>.slot : 0, y: lifted ? -19 : 0)
                    .foregroundStyle(Color.accentColor)
                Glyph(name: "wifi")
            }
            Text("⌘").font(.system(size: 15, weight: .medium))
                .frame(width: 30, height: 28)
                .background(.quaternary, in: .rect(cornerRadius: 7))
        }
        .task {
            guard !still else { moved = true; return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.1))
                withAnimation(.easeOut(duration: 0.15)) { lifted = true }
                try? await Task.sleep(for: .milliseconds(150))
                withAnimation(.spring(duration: 0.4, bounce: 0)) { moved.toggle() }
                try? await Task.sleep(for: .milliseconds(300))
                withAnimation(.easeIn(duration: 0.15)) { lifted = false }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Bar<Content: View>: View {
    static var slot: CGFloat { 34 }
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 0) { content }
            .padding(.horizontal, 10)
            .frame(height: 40)
            .background(.quinary, in: .capsule)
            .overlay(Capsule().strokeBorder(.quaternary))
            .accessibilityHidden(true)
    }
}

private struct Glyph: View {
    let name: String
    var body: some View { Image(systemName: name).font(.system(size: 14)).frame(width: 34) }
}

private struct Arrow: View {
    let tucked: Bool
    var body: some View { Image(nsImage: tucked ? Chevron.tucked : Chevron.open).frame(width: 34) }
}
