import Foundation

/// Un acorde separado en partes para armarlo con botones: nota, alteración, tipo y bajo.
/// `F#m7/E` → nota F, ♯, tipo `m7`, bajo `E`.
public struct ChordName: Hashable, Sendable {
    public var root: String
    public var accidental: String
    public var quality: String
    public var bass: String?

    public static let roots = ["C", "D", "E", "F", "G", "A", "B"]
    /// Tipos más usados, en el orden de los botones.
    public static let qualities = ["", "m", "7", "m7", "maj7", "sus2", "sus4", "add9", "6", "dim", "aug"]
    /// Bajos posibles, con sostenidos y bemoles.
    public static let basses = ["C", "C#", "Db", "D", "D#", "Eb", "E", "F", "F#", "Gb", "G", "G#", "Ab", "A", "A#", "Bb", "B"]

    public init(root: String = "C", accidental: String = "", quality: String = "", bass: String? = nil) {
        self.root = root
        self.accidental = accidental
        self.quality = quality
        self.bass = bass
    }

    /// Lee un nombre escrito; `nil` si no empieza por una nota.
    public init?(_ name: String) {
        let s = name.trimmingCharacters(in: .whitespaces)
        guard let first = s.first, ChordName.roots.contains(String(first)) else { return nil }
        var rest = Substring(s.dropFirst())
        var accidental = ""
        if let a = rest.first, a == "#" || a == "b" {
            accidental = String(a)
            rest = rest.dropFirst()
        }
        var bass: String?
        if let slash = rest.lastIndex(of: "/") {
            let b = String(rest[rest.index(after: slash)...])
            if ChordName.basses.contains(b) {
                bass = b
                rest = rest[..<slash]
            }
        }
        self.init(root: String(first), accidental: accidental, quality: String(rest), bass: bass)
    }

    public var name: String {
        root + accidental + quality + (bass.map { "/" + $0 } ?? "")
    }
}
