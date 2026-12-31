import AppKit
import Carbon.HIToolbox
import ClipBarCore
import ServiceManagement
import SwiftUI

/// Réglages et état affichés dans la fenêtre.
@MainActor
final class AppState: ObservableObject {
    @Published var isPaused = false
    @Published var launchAtLogin = false
    @Published var accessDenied = false
    @Published var notice: String?
    /// Change à chaque ouverture, pour remonter la liste et reprendre le focus.
    @Published var openCount = 0
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let pasteboard: NSPasteboard
    private let store: HistoryStore
    private let state = AppState()
    private var monitor: ClipboardMonitor!
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var hotKey: HotKey?
    private var keyMonitor: Any?

    override init() {
        // Ces deux variables permettent d'essayer l'app sans toucher au vrai presse-papiers ni au vrai historique.
        let environment = ProcessInfo.processInfo.environment
        pasteboard = environment["CLIPBAR_PASTEBOARD"].map { NSPasteboard(name: .init($0)) } ?? .general
        let directory = environment["CLIPBAR_DATA_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? URL.applicationSupportDirectory.appendingPathComponent("ClipBar", isDirectory: true)
        store = HistoryStore(directory: directory)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        monitor = ClipboardMonitor(pasteboard: pasteboard) { [store] capture in
            Task { await store.add(capture) }
        }
        monitor.start()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.autosaveName = "ClipBar"
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "ClipBar")
            button.toolTip = "ClipBar : historique des copies (⌃⌥V)"
            button.target = self
            button.action = #selector(togglePopover)
        }

        let actions = HistoryActions(
            copy: { [weak self] in self?.copy($0) },
            togglePause: { [weak self] in self?.togglePause() },
            toggleLaunchAtLogin: { [weak self] in self?.toggleLaunchAtLogin() },
            clear: { [weak self] in self?.confirmClear() },
            openPrivacySettings: { [weak self] in self?.openPrivacySettings() },
            quit: { NSApp.terminate(nil) })
        popover.contentViewController = NSHostingController(
            rootView: HistoryView(store: store, state: state, actions: actions))
        popover.contentSize = NSSize(width: 380, height: 520)
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self

        hotKey = HotKey(keyCode: kVK_ANSI_V, modifiers: controlKey | optionKey) { [weak self] in
            MainActor.assumeIsolated { self?.togglePopover() }
        }
        if hotKey == nil { NSLog("ClipBar : le raccourci ⌃⌥V est déjà pris par une autre app.") }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.flush()
    }

    // MARK: Fenêtre

    @objc private func togglePopover() {
        popover.isShown ? popover.performClose(nil) : showPopover()
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        monitor.poll()
        store.query = ""
        store.selectFirst()
        state.notice = nil
        state.launchAtLogin = SMAppService.mainApp.status == .enabled
        if #available(macOS 15.4, *) {
            state.accessDenied = pasteboard.accessBehavior == .alwaysDeny
        }
        state.openCount += 1

        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.handleKey(event) ?? false } ? nil : event
        }
    }

    func popoverDidClose(_ notification: Notification) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    /// Touches physiques 1 à 9 : ⌘1 marche ainsi sur un clavier AZERTY, sans Maj.
    private static let digitKeyCodes = [
        kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
    ]

    /// Renvoie `true` si la touche a été traitée.
    private func handleKey(_ event: NSEvent) -> Bool {
        guard event.window === popover.contentViewController?.view.window else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let keyCode = Int(event.keyCode)
        let visible = store.visibleItems
        let selected = visible.first { $0.id == store.selectedID }

        if modifiers == .command {
            if let index = Self.digitKeyCodes.firstIndex(of: keyCode) {
                if index < visible.count { copy(visible[index]) }
                return true
            }
            switch event.charactersIgnoringModifiers {
            case "p":
                if let selected { store.togglePin(selected) }
                return true
            case "q":
                NSApp.terminate(nil)
                return true
            default:
                break
            }
            if keyCode == kVK_Delete, store.query.isEmpty {
                if let selected { store.delete(selected) }
                return true
            }
            return false
        }

        guard modifiers.isEmpty else { return false }
        switch keyCode {
        case kVK_DownArrow: store.moveSelection(by: 1)
        case kVK_UpArrow: store.moveSelection(by: -1)
        case kVK_Return, kVK_ANSI_KeypadEnter: if let selected { copy(selected) }
        case kVK_Escape: store.query.isEmpty ? popover.performClose(nil) : (store.query = "")
        default: return false
        }
        return true
    }

    // MARK: Actions

    private func copy(_ item: ClipItem) {
        let imageData = store.imageURL(for: item).flatMap { try? Data(contentsOf: $0) }
        guard Clipboard.write(item, imageData: imageData, to: pasteboard) else {
            state.notice = item.kind == .files ? "Ce fichier n'existe plus." : "Copie impossible."
            return
        }
        monitor.ignoreCurrentContents()
        store.markUsed(item)
        popover.performClose(nil)
        // Rend la main à l'app précédente : ⌘V colle tout de suite.
        NSApp.hide(nil)
    }

    private func togglePause() {
        state.isPaused.toggle()
        monitor.isPaused = state.isPaused
        statusItem.button?.appearsDisabled = state.isPaused
    }

    private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            state.notice = "Réglage impossible. Place ClipBar dans Applications."
        }
        state.launchAtLogin = SMAppService.mainApp.status == .enabled
        if SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    private func confirmClear() {
        popover.performClose(nil)
        let alert = NSAlert()
        alert.messageText = "Effacer l'historique ?"
        alert.informativeText = "Les éléments épinglés sont gardés. Le reste est supprimé définitivement."
        alert.addButton(withTitle: "Effacer").hasDestructiveAction = true
        alert.addButton(withTitle: "Annuler")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { store.clear() }
    }

    private func openPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension") else { return }
        NSWorkspace.shared.open(url)
    }
}
