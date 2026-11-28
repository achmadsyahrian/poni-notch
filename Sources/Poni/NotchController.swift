import AppKit
import SwiftUI

/// Panel tanpa bingkai yang duduk di atas menu bar, tepat di notch.
final class NotchPanel: NSPanel {
    init(size: CGSize) {
        super.init(contentRect: CGRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class ClickThroughHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class NotchController {
    private let model = NotchModel()
    private let panel: NotchPanel
    private let windowSize = CGSize(width: 860, height: 480)
    private var monitors: [Any] = []
    private var openWork: DispatchWorkItem?
    private var closeWork: DispatchWorkItem?
    private var revealWork: DispatchWorkItem?
    private var watchers: [AnyObject] = []
    private var dragCount = NSPasteboard(name: .drag).changeCount
    private var draggingFiles = false

    init() {
        panel = NotchPanel(size: windowSize)
        let root = NotchRootView(model: model, media: model.media, stats: model.stats, lyrics: model.media.lyrics,
                                 sessions: model.sessions)
        panel.contentView = ClickThroughHostingView(rootView: root)
        position()
        panel.orderFrontRegardless()

        model.media.start()
        model.clipboard.start()
        startWatchers()
        PoniPaths.installHookScript()
        model.sessions.onAttention = { [weak model] s in
            guard NoticeSetting.claude.enabled else { return }
            model?.show(.claude(project: s.project, needsPermission: s.state == .ask))
        }
        model.sessions.start()

        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] e in self?.handle(e) }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event)
            return event
        }) {
            monitors.append(local)
        }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in self?.position() }
    }

    private func startWatchers() {
        let model = self.model
        watchers = [
            PowerWatcher { battery in
                guard NoticeSetting.charge.enabled else { return }
                model.show(.charge(battery: battery))
            },
            VolumeWatcher { level, muted in
                guard NoticeSetting.hud.enabled else { return }
                model.show(.volume(level: level, muted: muted))
            },
            BrightnessWatcher { level in
                guard NoticeSetting.hud.enabled else { return }
                model.show(.brightness(level: level))
            },
            BluetoothWatcher { name, kind, connected, battery in
                guard NoticeSetting.bluetooth.enabled else { return }
                model.show(.bluetooth(name: name, device: kind, connected: connected, battery: battery))
            }
        ]
    }

    private var screen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }

    private func position() {
        guard let screen else { return }
        let frame = screen.frame
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            model.notch = CGSize(width: frame.width - left.width - right.width,
                                 height: screen.safeAreaInsets.top)
        } else {
            model.notch = CGSize(width: 185, height: 32)
        }
        panel.setFrame(CGRect(x: frame.midX - windowSize.width / 2,
                              y: frame.maxY - windowSize.height,
                              width: windowSize.width, height: windowSize.height),
                       display: true)
    }

    /// Area yang "hidup" untuk mouse, dalam koordinat layar.
    private func hotRect() -> CGRect {
        guard let screen else { return .zero }
        let size = model.bodySize(model.palette, NotchContent.from(model.media))
        // Saat menyeret file, area notch dibuat lebih besar supaya mudah dituju.
        let pad: CGFloat = draggingFiles && !model.isOpen ? 30 : (model.isOpen ? 4 : 2)
        return CGRect(x: screen.frame.midX - size.width / 2 - pad,
                      y: screen.frame.maxY - size.height - pad,
                      width: size.width + 2 * pad,
                      height: size.height + pad + 1)
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            dragCount = NSPasteboard(name: .drag).changeCount
            draggingFiles = false
            // Klik di luar panel saat sedang mengetik: tutup.
            if model.isOpen && model.holdOpen && !hotRect().contains(NSEvent.mouseLocation) {
                model.holdOpen = false
                close()
            }
        case .leftMouseUp:
            draggingFiles = false
        case .leftMouseDragged:
            // Pasteboard drag berubah = sesi drag baru dimulai; cek apakah isinya file.
            let pb = NSPasteboard(name: .drag)
            if !draggingFiles && pb.changeCount != dragCount {
                draggingFiles = pb.types?.contains(.fileURL) ?? false
            }
        default: break
        }
        track()
    }

    private func track() {
        let inside = hotRect().contains(NSEvent.mouseLocation)
        panel.ignoresMouseEvents = !inside
        if inside {
            closeWork?.cancel()
            closeWork = nil
            if draggingFiles && model.tab != .shelf {
                withAnimation(model.palette.tabSpring) { model.tab = .shelf }
            }
            if !model.isOpen && openWork == nil { schedule(open: true, after: draggingFiles ? 0 : 0.06) }
        } else {
            openWork?.cancel()
            openWork = nil
            if model.isOpen && !model.holdOpen && closeWork == nil { schedule(open: false, after: 0.18) }
        }
    }

    private func schedule(open: Bool, after delay: Double) {
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if open { self.open() } else { self.close() }
        }
        if open { openWork = work } else { closeWork = work }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func open() {
        openWork = nil
        model.dismissNotice()
        let p = model.palette
        withAnimation(p.openSpring) { model.isOpen = true }
        model.stats.start()
        let reveal = DispatchWorkItem { [weak self] in
            withAnimation(.easeOut(duration: 0.32)) { self?.model.reveal = true }
        }
        revealWork = reveal
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.07, execute: reveal)
    }

    private func close() {
        closeWork = nil
        revealWork?.cancel()
        withAnimation(.easeIn(duration: 0.12)) { model.reveal = false }
        withAnimation(Palette.closeSpring) { model.isOpen = false }
        model.stats.stop()
        model.dropTargeted = false
        model.holdOpen = false
        panel.ignoresMouseEvents = true
        // Panel jadi "key window" begitu ada yang diklik (mis. tab). Fokus keyboard dikembalikan ke aplikasi
        // yang sedang dipakai, tapi baru SETELAH animasi menutup selesai: orderOut di tengah animasi
        // akan memotongnya (hard cut).
        guard panel.isKeyWindow else { return }
        panel.makeFirstResponder(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, !self.model.isOpen, self.panel.isKeyWindow else { return }
            self.panel.orderOut(nil)
            self.panel.orderFrontRegardless()
        }
    }
}
