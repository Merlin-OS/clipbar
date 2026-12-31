import AppKit
import ClipBarCore
import SwiftUI

struct HistoryActions {
    let copy: (ClipItem) -> Void
    let togglePause: () -> Void
    let toggleLaunchAtLogin: () -> Void
    let clear: () -> Void
    let openPrivacySettings: () -> Void
    let quit: () -> Void
}

struct HistoryView: View {
    @ObservedObject var store: HistoryStore
    @ObservedObject var state: AppState
    let actions: HistoryActions
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Divider()
            if state.accessDenied { accessBanner }
            content
            Divider()
            footer
        }
        .frame(width: 380, height: 520)
        .onChange(of: state.openCount, initial: true) { searchFocused = true }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Rechercher dans les copies", text: $store.query)
                .textFieldStyle(.plain)
                .focused($searchFocused)
            if !store.query.isEmpty {
                Button { store.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Effacer la recherche")
            }
        }
        .font(.system(size: 14))
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var accessBanner: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "lock.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("macOS empêche ClipBar de lire tes copies.").font(.callout.weight(.medium))
                Button("Ouvrir Confidentialité et sécurité", action: actions.openPrivacySettings)
                    .buttonStyle(.link)
                    .font(.callout)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(.orange.opacity(0.12))
    }

    @ViewBuilder private var content: some View {
        let items = store.visibleItems
        if items.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: store.query.isEmpty ? "doc.on.clipboard" : "magnifyingglass")
                    .font(.system(size: 28))
                    .foregroundStyle(.tertiary)
                    .padding(.bottom, 4)
                Text(store.query.isEmpty ? "Rien de copié pour l'instant" : "Aucun résultat")
                    .font(.headline)
                Text(store.query.isEmpty ? "Copie un texte avec ⌘C, il apparaîtra ici." : "Essaie un autre mot.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            ClipRow(
                                item: item,
                                imageURL: store.imageURL(for: item),
                                shortcut: index < 9 ? "⌘\(index + 1)" : nil,
                                isSelected: item.id == store.selectedID,
                                copy: { actions.copy(item) },
                                togglePin: { store.togglePin(item) },
                                delete: { store.delete(item) })
                        }
                    }
                    .padding(6)
                }
                .onChange(of: store.selectedID) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
                .onChange(of: state.openCount) {
                    if let first = store.visibleItems.first { proxy.scrollTo(first.id, anchor: .top) }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Group {
                if let notice = state.notice {
                    Text(notice).foregroundStyle(.orange)
                } else if state.isPaused {
                    Label("En pause", systemImage: "pause.fill").foregroundStyle(.orange)
                } else {
                    Text(store.items.count == 1 ? "1 élément" : "\(store.items.count) éléments").foregroundStyle(.secondary)
                }
            }
            .font(.callout)
            Spacer()
            Menu {
                Button(state.isPaused ? "Reprendre l'enregistrement" : "Mettre en pause", action: actions.togglePause)
                Toggle("Ouvrir au démarrage du Mac", isOn: Binding(
                    get: { state.launchAtLogin }, set: { _ in actions.toggleLaunchAtLogin() }))
                Divider()
                Button("Effacer l'historique…", action: actions.clear).disabled(store.items.allSatisfy(\.pinned))
                Divider()
                Button("Quitter ClipBar", action: actions.quit)
            } label: {
                Image(systemName: "gearshape")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Réglages")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

private struct ClipRow: View {
    let item: ClipItem
    let imageURL: URL?
    let shortcut: String?
    let isSelected: Bool
    let copy: () -> Void
    let togglePin: () -> Void
    let delete: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            icon.frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 3) {
                preview
                Text(details).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(8)
        .background(background, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture(perform: copy)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Copier", action: copy)
            Button(item.pinned ? "Désépingler" : "Épingler", action: togglePin)
            Divider()
            Button("Supprimer", role: .destructive, action: delete)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, copy)
        .accessibilityAction(named: item.pinned ? "Désépingler" : "Épingler", togglePin)
        .accessibilityAction(named: "Supprimer", delete)
    }

    private var background: Color {
        if isSelected { return Color.accentColor.opacity(0.18) }
        return isHovered ? Color.primary.opacity(0.06) : .clear
    }

    @ViewBuilder private var icon: some View {
        if let icon = IconCache.appIcon(bundleID: item.sourceBundleID) {
            Image(nsImage: icon).resizable()
        } else {
            Image(systemName: "doc.on.clipboard").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var preview: some View {
        switch item.kind {
        case .image:
            if let imageURL, let thumbnail = IconCache.thumbnail(at: imageURL) {
                Image(nsImage: thumbnail)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 220, maxHeight: 90, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.12)))
            } else {
                Text("Image")
            }
        case .files:
            Label(item.preview, systemImage: item.filePaths.count > 1 ? "doc.on.doc" : "doc").lineLimit(2)
        case .link:
            Text(item.preview).foregroundStyle(Color.accentColor).lineLimit(2)
        case .text:
            Text(item.preview).lineLimit(3)
        }
    }

    private var details: String {
        var parts: [String] = []
        if let name = item.sourceName { parts.append(name) }
        if let width = item.imageWidth, let height = item.imageHeight { parts.append("\(width) × \(height)") }
        if item.filePaths.count > 1 { parts.append("\(item.filePaths.count) fichiers") }
        parts.append(Self.relativeDate(item.date))
        return parts.joined(separator: " · ")
    }

    private static let formatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.unitsStyle = .short
        return formatter
    }()

    private static func relativeDate(_ date: Date) -> String {
        Date().timeIntervalSince(date) < 60 ? "à l'instant" : formatter.localizedString(for: date, relativeTo: Date())
    }

    @ViewBuilder private var trailing: some View {
        HStack(spacing: 8) {
            if isHovered {
                Button(action: delete) { Image(systemName: "trash") }
                    .help("Supprimer")
            }
            if isHovered || item.pinned {
                Button(action: togglePin) { Image(systemName: item.pinned ? "pin.fill" : "pin") }
                    .help(item.pinned ? "Désépingler" : "Épingler")
                    .foregroundStyle(item.pinned ? Color.accentColor : .secondary)
            }
            if !isHovered, let shortcut {
                Text(shortcut).font(.caption.monospacedDigit()).foregroundStyle(.tertiary)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .frame(height: 22)
    }
}

/// Icônes d'apps et miniatures, gardées en mémoire pour un défilement fluide.
@MainActor
private enum IconCache {
    private static let cache = NSCache<NSString, NSImage>()

    static func appIcon(bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let cached = cache.object(forKey: bundleID as NSString) { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        cache.setObject(icon, forKey: bundleID as NSString)
        return icon
    }

    static func thumbnail(at url: URL) -> NSImage? {
        if let cached = cache.object(forKey: url.path as NSString) { return cached }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 440,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let thumbnail = NSImage(cgImage: image, size: NSSize(width: image.width / 2, height: image.height / 2))
        cache.setObject(thumbnail, forKey: url.path as NSString)
        return thumbnail
    }
}
