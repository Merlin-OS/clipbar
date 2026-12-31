import AppKit
import Foundation
import Testing
@testable import ClipBarCore

@MainActor
struct HistoryStoreTests {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("clipbar-tests-\(UUID().uuidString)")

    private func text(_ string: String) -> Capture { Capture(content: .text(string, rich: [:]), sourceName: "Notes") }

    private func png(_ color: NSColor) -> Data {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 3, bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        for x in 0..<4 { for y in 0..<3 { bitmap.setColor(color, atX: x, y: y) } }
        return bitmap.representation(using: .png, properties: [:])!
    }

    @Test func newestFirstWithoutDuplicates() async {
        let store = HistoryStore(directory: directory)
        for (index, string) in ["un", "deux", "un"].enumerated() {
            await store.add(text(string), at: Date(timeIntervalSince1970: Double(index)))
        }
        #expect(store.items.map(\.text) == ["un", "deux"])
    }

    @Test func trimsOldestButKeepsPinned() async {
        let store = HistoryStore(directory: directory, limit: 2)
        await store.add(text("garde"), at: Date(timeIntervalSince1970: 0))
        store.togglePin(store.items[0])
        for index in 1...4 { await store.add(text("t\(index)"), at: Date(timeIntervalSince1970: Double(index))) }
        #expect(store.items.map(\.text) == ["t4", "t3", "garde"])
        #expect(store.visibleItems.map(\.text) == ["garde", "t4", "t3"])
        store.clear()
        #expect(store.items.map(\.text) == ["garde"])
    }

    @Test func survivesRestartWithPrivatePermissions() async throws {
        let store = HistoryStore(directory: directory)
        await store.add(text("bonjour"))
        await store.add(Capture(content: .image(png(.red))))
        store.flush()
        let reopened = HistoryStore(directory: directory)
        #expect(reopened.items == store.items)
        let file = directory.appendingPathComponent("history.json").path
        #expect(try FileManager.default.attributesOfItem(atPath: file)[.posixPermissions] as? Int == 0o600)
    }

    @Test func deletingAnImageRemovesItsFile() async throws {
        let store = HistoryStore(directory: directory)
        await store.add(Capture(content: .image(png(.blue))))
        let item = try #require(store.items.first)
        let url = try #require(store.imageURL(for: item))
        #expect(item.imageWidth == 4 && item.imageHeight == 3)
        #expect(FileManager.default.fileExists(atPath: url.path))
        store.delete(item)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func unreadableHistoryIsSetAside() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("pas du json".utf8).write(to: directory.appendingPathComponent("history.json"))
        #expect(HistoryStore(directory: directory).items.isEmpty)
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(files.contains { $0.hasPrefix("history-illisible-") })
    }

    @Test func searchIgnoresCaseAndAccents() async {
        let store = HistoryStore(directory: directory)
        await store.add(text("Réunion à 15 h"))
        await store.add(text("autre chose"))
        store.query = "reunion"
        #expect(store.visibleItems.map(\.text) == ["Réunion à 15 h"])
        #expect(store.selectedID == store.visibleItems.first?.id)
    }

    @Test func recognizesLinks() {
        #expect(HistoryStore.isLink("https://example.com/a?b=c"))
        #expect(!HistoryStore.isLink("voir https://example.com"))
        #expect(!HistoryStore.isLink("note:truc"))
    }
}

@MainActor
struct ClipboardTests {
    /// Un presse-papiers à part : les tests ne touchent jamais à celui de l'utilisateur.
    let pasteboard = NSPasteboard.withUniqueName()

    @Test func ignoresPasswords() {
        pasteboard.clearContents()
        pasteboard.setString("motdepasse", forType: .string)
        pasteboard.setString("", forType: .init("org.nspasteboard.ConcealedType"))
        #expect(Clipboard.read(from: pasteboard) == nil)
    }

    @Test func textKeepsItsFormattingWhenCopiedBack() async throws {
        pasteboard.clearContents()
        pasteboard.setString("gras", forType: .string)
        pasteboard.setData(Data("<b>gras</b>".utf8), forType: .html)
        let store = HistoryStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        await store.add(Capture(content: try #require(Clipboard.read(from: pasteboard))))
        let target = NSPasteboard.withUniqueName()
        #expect(Clipboard.write(store.items[0], imageData: nil, to: target))
        #expect(target.string(forType: .string) == "gras")
        #expect(target.data(forType: .html) == Data("<b>gras</b>".utf8))
    }

    @Test func missingFileLeavesClipboardAlone() async throws {
        let store = HistoryStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        await store.add(Capture(content: .files(["/n/existe/pas.txt"])))
        pasteboard.clearContents()
        pasteboard.setString("intact", forType: .string)
        #expect(!Clipboard.write(store.items[0], imageData: nil, to: pasteboard))
        #expect(pasteboard.string(forType: .string) == "intact")
    }

    @Test func pauseSkipsWhatWasCopiedMeanwhile() {
        var captured = 0
        let monitor = ClipboardMonitor(pasteboard: pasteboard) { _ in captured += 1 }
        monitor.isPaused = true
        pasteboard.clearContents()
        pasteboard.setString("secret", forType: .string)
        monitor.poll()
        monitor.isPaused = false
        monitor.poll()
        #expect(captured == 0)
        pasteboard.clearContents()
        pasteboard.setString("visible", forType: .string)
        monitor.poll()
        #expect(captured == 1)
    }
}
