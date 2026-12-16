import Foundation

/// Quién canta una línea.
public enum Voice: String, CaseIterable, Codable, Sendable {
    case woman, man, together

    public var title: String {
        switch self {
        case .woman: return "Mujer"
        case .man: return "Hombre"
        case .together: return "Juntos"
        }
    }
}

/// Cómo se pinta una marca de voz.
public enum VoiceStyle: String, CaseIterable, Codable, Sendable {
    /// Barra de color a la izquierda de la línea (el estilo de siempre).
    case stripe
    /// Color translúcido encima de las letras, como un plumón.
    case highlight
    /// Línea de color por debajo de las letras.
    case underline

    public var title: String {
        switch self {
        case .stripe: return "Franja"
        case .highlight: return "Marcatextos"
        case .underline: return "Subrayado"
        }
    }
}

/// Estilo y palabras de una marca de voz. Se guarda en `AnnotationRecord.detail`
/// como `"highlight"` (toda la línea) o `"highlight:2-4"` (de la palabra 2 a la 4, contando desde 0).
/// Las marcas antiguas no tienen detalle y son franjas de toda la línea.
public struct VoiceMarkDetail: Hashable, Sendable {
    public var style: VoiceStyle
    /// Palabras marcadas; `nil` = toda la línea. Las franjas siempre son de toda la línea.
    public var words: ClosedRange<Int>?

    public init(style: VoiceStyle = .stripe, words: ClosedRange<Int>? = nil) {
        self.style = style
        self.words = style == .stripe ? nil : words
    }

    public init(_ raw: String?) {
        guard let raw, !raw.isEmpty else { self.init(); return }
        let parts = raw.split(separator: ":", maxSplits: 1)
        let style = VoiceStyle(rawValue: String(parts[0])) ?? .stripe
        var words: ClosedRange<Int>?
        if parts.count == 2 {
            let bounds = parts[1].split(separator: "-").compactMap { Int($0) }
            if bounds.count == 2, bounds[0] >= 0, bounds[0] <= bounds[1] { words = bounds[0]...bounds[1] }
        }
        self.init(style: style, words: words)
    }

    public var raw: String {
        guard let words else { return style.rawValue }
        return "\(style.rawValue):\(words.lowerBound)-\(words.upperBound)"
    }

    /// Letras marcadas dentro de `text` (de la primera letra de la primera palabra
    /// a la última letra de la última). Toda la línea si no hay palabras elegidas.
    public func characterRange(in text: String) -> Range<Int> {
        let all = 0..<text.count
        guard let words else { return all }
        let ranges = SongLine.wordRanges(in: text)
        guard !ranges.isEmpty, words.lowerBound < ranges.count else { return all }
        let last = min(words.upperBound, ranges.count - 1)
        return ranges[words.lowerBound].lowerBound..<ranges[last].upperBound
    }

    /// Dos marcas del mismo estilo que tocan alguna palabra en común.
    public func overlaps(_ other: VoiceMarkDetail) -> Bool {
        guard style == other.style else { return false }
        guard let a = words, let b = other.words else { return true }
        return a.overlaps(b)
    }
}

/// Dibujo propio para un instrumento que no tiene emoji.
public enum InstrumentArt: String, Sendable {
    case cajon, shakers
}

/// Instrumento que entra o sale en una línea.
public struct Instrument: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    /// Nombre corto para la etiqueta del margen.
    public let short: String
    public let emoji: String
    /// Si lo hay, se pinta este dibujo en lugar del emoji.
    public let art: InstrumentArt?

    public init(id: String, name: String, short: String, emoji: String, art: InstrumentArt? = nil) {
        self.id = id
        self.name = name
        self.short = short
        self.emoji = emoji
        self.art = art
    }

    public static let all: [Instrument] = [
        Instrument(id: "guitar", name: "Guitarra", short: "Guitarra", emoji: "🎸"),
        Instrument(id: "electric", name: "Guitarra eléctrica", short: "Eléctrica", emoji: "⚡️"),
        Instrument(id: "bass", name: "Bajo", short: "Bajo", emoji: "🎸"),
        Instrument(id: "piano", name: "Piano / teclado", short: "Piano", emoji: "🎹"),
        Instrument(id: "drums", name: "Batería", short: "Batería", emoji: "🥁"),
        Instrument(id: "cajon", name: "Cajón peruano", short: "Cajón", emoji: "📦", art: .cajon),
        Instrument(id: "shakers", name: "Shakers", short: "Shakers", emoji: "🥚", art: .shakers),
        Instrument(id: "percussion", name: "Percusión", short: "Percusión", emoji: "🪘"),
        Instrument(id: "strings", name: "Violín / cuerdas", short: "Cuerdas", emoji: "🎻"),
        Instrument(id: "winds", name: "Vientos", short: "Vientos", emoji: "🎺"),
        Instrument(id: "voice", name: "Voz", short: "Voz", emoji: "🎤"),
        Instrument(id: "claps", name: "Palmas", short: "Palmas", emoji: "👏"),
    ]

    public static func find(_ id: String) -> Instrument? { all.first { $0.id == id } }
}

/// Si el instrumento entra o sale en esa línea.
public enum InstrumentCue: String, CaseIterable, Codable, Sendable {
    case enters, exits

    public var title: String { self == .enters ? "Entra" : "Sale" }
}

/// Indicación musical que se pega a una línea: un símbolo de SF Symbols o un texto.
public struct Sticker: Identifiable, Hashable, Sendable {
    public enum Look: Hashable, Sendable {
        case symbol(String)
        case text(String)
    }

    public let id: String
    public let name: String
    public let look: Look

    public static let all: [Sticker] = [
        Sticker(id: "arrow", name: "Flecha", look: .symbol("arrow.right")),
        Sticker(id: "repeat", name: "Repetir", look: .symbol("repeat")),
        Sticker(id: "x2", name: "Dos veces", look: .text("x2")),
        Sticker(id: "x3", name: "Tres veces", look: .text("x3")),
        Sticker(id: "pause", name: "Pausa", look: .symbol("pause.fill")),
        Sticker(id: "stop", name: "Parar", look: .symbol("hand.raised.fill")),
        Sticker(id: "attention", name: "Atención", look: .symbol("exclamationmark.triangle.fill")),
        Sticker(id: "eye", name: "Ojo", look: .symbol("eye.fill")),
        Sticker(id: "star", name: "Importante", look: .symbol("star.fill")),
        Sticker(id: "p", name: "Piano (suave)", look: .text("p")),
        Sticker(id: "mf", name: "Mezzoforte", look: .text("mf")),
        Sticker(id: "f", name: "Forte (fuerte)", look: .text("f")),
        Sticker(id: "cresc", name: "Crescendo", look: .text("cresc.")),
        Sticker(id: "dim", name: "Decrescendo", look: .text("dim.")),
        Sticker(id: "rit", name: "Ritardando", look: .text("rit.")),
        Sticker(id: "fermata", name: "Calderón (sostener)", look: .text("𝄐")),
        Sticker(id: "solo", name: "Solo instrumental", look: .text("Solo")),
        Sticker(id: "all", name: "Todos", look: .text("Todos")),
    ]

    public static func find(_ id: String) -> Sticker? { all.first { $0.id == id } }
}

/// Qué tipo de anotación es (se guarda como texto en la base de datos).
public enum AnnotationKind: String, Codable, Sendable {
    case voice, instrument, sticker, note, melody
}

/// Línea de una canción: bloque y posición dentro del bloque.
public struct LineAnchor: Hashable, Codable, Sendable, Identifiable {
    public var id: Self { self }
    public var block: Int
    public var line: Int

    public init(block: Int, line: Int) {
        self.block = block
        self.line = line
    }
}
