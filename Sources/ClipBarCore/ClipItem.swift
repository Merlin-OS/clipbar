import Foundation

/// Une entrée de l'historique.
public struct ClipItem: Identifiable, Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case text, link, image, files
    }

    public let id: UUID
    public let kind: Kind
    /// Le texte copié, le lien, ou les chemins des fichiers (un par ligne). Vide pour une image.
    public let text: String
    /// Versions mises en forme (RTF, HTML) du même texte, par type de presse-papiers.
    public let rich: [String: Data]
    public let imageFile: String?
    public let imageWidth: Int?
    public let imageHeight: Int?
    /// Empreinte du contenu, pour reconnaître une copie déjà présente.
    public let fingerprint: String
    public var date: Date
    public var pinned: Bool
    public var sourceBundleID: String?
    public var sourceName: String?

    public var filePaths: [String] {
        kind == .files ? text.split(separator: "\n").map(String.init) : []
    }

    /// Texte court pour la liste : inutile de mettre en page un roman pour deux lignes.
    public var preview: String {
        switch kind {
        case .image:
            return "Image"
        case .files:
            return filePaths.map { ($0 as NSString).lastPathComponent }.joined(separator: ", ")
        case .text, .link:
            return String(text.prefix(400)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    func matches(_ query: String) -> Bool {
        text.localizedStandardContains(query)
            || (sourceName?.localizedStandardContains(query) ?? false)
            || (kind == .image && "image".localizedStandardContains(query))
    }
}

/// Ce qui vient d'être lu dans le presse-papiers, avant d'entrer dans l'historique.
public struct Capture: Sendable {
    public enum Content: Sendable {
        case text(String, rich: [String: Data])
        case image(Data)
        case files([String])
    }

    public let content: Content
    public var sourceBundleID: String?
    public var sourceName: String?

    public init(content: Content, sourceBundleID: String? = nil, sourceName: String? = nil) {
        self.content = content
        self.sourceBundleID = sourceBundleID
        self.sourceName = sourceName
    }
}
