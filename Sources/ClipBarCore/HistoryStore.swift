import AppKit
import CryptoKit
import Foundation

/// L'historique, gardé sur ce Mac uniquement.
@MainActor
public final class HistoryStore: ObservableObject {
    @Published public private(set) var items: [ClipItem] = []
    @Published public var query = "" {
        didSet { if query != oldValue { selectFirst() } }
    }
    @Published public var selectedID: ClipItem.ID?

    public let directory: URL
    private let limit: Int
    private var saveTask: Task<Void, Never>?

    private var historyFile: URL { directory.appendingPathComponent("history.json") }
    private var imagesDirectory: URL { directory.appendingPathComponent("images", isDirectory: true) }

    public init(directory: URL, limit: Int = 200) {
        self.directory = directory
        self.limit = limit
        try? FileManager.default.createDirectory(
            at: imagesDirectory, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        load()
    }

    // MARK: Lecture

    /// Les épinglés d'abord, puis du plus récent au plus ancien.
    public var visibleItems: [ClipItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = trimmed.isEmpty ? items : items.filter { $0.matches(trimmed) }
        return found.filter(\.pinned) + found.filter { !$0.pinned }
    }

    public func imageURL(for item: ClipItem) -> URL? {
        item.imageFile.map { imagesDirectory.appendingPathComponent($0) }
    }

    // MARK: Ajout

    public func add(_ capture: Capture, at date: Date = Date()) async {
        switch capture.content {
        case let .text(string, rich):
            let kind: ClipItem.Kind = Self.isLink(string) ? .link : .text
            insert(kind: kind, text: string, rich: rich, fingerprint: Self.hash(Data(string.utf8)), capture: capture, date: date)

        case let .files(paths):
            let text = paths.joined(separator: "\n")
            insert(kind: .files, text: text, fingerprint: Self.hash(Data(("files:" + text).utf8)), capture: capture, date: date)

        case let .image(data):
            // La conversion d'une grande capture d'écran est lente : hors du fil principal.
            let prepared = await Task.detached(priority: .userInitiated) { () -> (Data, Int, Int, String)? in
                guard let bitmap = NSBitmapImageRep(data: data),
                      let png = bitmap.representation(using: .png, properties: [:]) else { return nil }
                return (png, bitmap.pixelsWide, bitmap.pixelsHigh, Self.hash(png))
            }.value
            guard let (png, width, height, fingerprint) = prepared else { return }
            if promoteExisting(fingerprint: fingerprint, capture: capture, date: date) { return }
            let name = UUID().uuidString + ".png"
            let url = imagesDirectory.appendingPathComponent(name)
            guard (try? png.write(to: url, options: .atomic)) != nil else { return }
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            insert(kind: .image, text: "", imageFile: name, imageSize: (width, height),
                   fingerprint: fingerprint, capture: capture, date: date)
        }
    }

    private func insert(kind: ClipItem.Kind, text: String, rich: [String: Data] = [:], imageFile: String? = nil,
                        imageSize: (Int, Int)? = nil, fingerprint: String, capture: Capture, date: Date) {
        if promoteExisting(fingerprint: fingerprint, capture: capture, date: date) { return }
        items.append(ClipItem(
            id: UUID(), kind: kind, text: text, rich: rich, imageFile: imageFile,
            imageWidth: imageSize?.0, imageHeight: imageSize?.1, fingerprint: fingerprint,
            date: date, pinned: false, sourceBundleID: capture.sourceBundleID, sourceName: capture.sourceName))
        sortAndTrim()
    }

    /// Recopier la même chose la remonte en tête au lieu de créer un doublon.
    private func promoteExisting(fingerprint: String, capture: Capture, date: Date) -> Bool {
        guard let index = items.firstIndex(where: { $0.fingerprint == fingerprint }) else { return false }
        items[index].date = date
        items[index].sourceBundleID = capture.sourceBundleID
        items[index].sourceName = capture.sourceName
        sortAndTrim()
        return true
    }

    private func sortAndTrim() {
        items.sort { $0.date > $1.date }
        let expired = items.filter { !$0.pinned }.dropFirst(limit)
        remove(Set(expired.map(\.id)))
        scheduleSave()
    }

    // MARK: Actions

    public func markUsed(_ item: ClipItem, at date: Date = Date()) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].date = date
        sortAndTrim()
    }

    public func togglePin(_ item: ClipItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].pinned.toggle()
        sortAndTrim()
    }

    public func delete(_ item: ClipItem) {
        let visible = visibleItems
        if selectedID == item.id, let index = visible.firstIndex(where: { $0.id == item.id }) {
            let next = index + 1 < visible.count ? index + 1 : index - 1
            selectedID = next >= 0 ? visible[next].id : nil
        }
        remove([item.id])
        scheduleSave()
    }

    /// Efface tout sauf les éléments épinglés.
    public func clear() {
        remove(Set(items.filter { !$0.pinned }.map(\.id)))
        selectFirst()
        flush()
    }

    private func remove(_ ids: Set<ClipItem.ID>) {
        guard !ids.isEmpty else { return }
        for item in items where ids.contains(item.id) {
            if let url = imageURL(for: item) { try? FileManager.default.removeItem(at: url) }
        }
        items.removeAll { ids.contains($0.id) }
    }

    // MARK: Sélection au clavier

    public func selectFirst() {
        selectedID = visibleItems.first?.id
    }

    public func moveSelection(by offset: Int) {
        let visible = visibleItems
        guard !visible.isEmpty else { return }
        let current = visible.firstIndex { $0.id == selectedID } ?? (offset > 0 ? -1 : visible.count)
        selectedID = visible[min(max(current + offset, 0), visible.count - 1)].id
    }

    // MARK: Disque

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    public func flush() {
        saveTask?.cancel()
        do {
            try JSONEncoder().encode(items).write(to: historyFile, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: historyFile.path)
        } catch {
            NSLog("ClipBar : enregistrement impossible : \(error.localizedDescription)")
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: historyFile) else { return }
        do {
            items = try JSONDecoder().decode([ClipItem].self, from: data)
        } catch {
            // On met le fichier illisible de côté plutôt que de l'écraser.
            let backup = directory.appendingPathComponent("history-illisible-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: historyFile, to: backup)
            return
        }
        let known = Set(items.compactMap(\.imageFile))
        for file in (try? FileManager.default.contentsOfDirectory(atPath: imagesDirectory.path)) ?? []
        where !known.contains(file) {
            try? FileManager.default.removeItem(at: imagesDirectory.appendingPathComponent(file))
        }
    }

    // MARK: Outils

    nonisolated static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    nonisolated static func isLink(_ string: String) -> Bool {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count < 4096, !trimmed.contains(where: \.isWhitespace),
              let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else { return false }
        return (["http", "https"].contains(scheme) && url.host != nil) || scheme == "mailto"
    }
}
