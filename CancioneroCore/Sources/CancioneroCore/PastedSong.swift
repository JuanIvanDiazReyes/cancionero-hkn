import Foundation

/// Convierte una canción pegada como texto (de una web, WhatsApp, un PDF…) al formato de la app.
///
/// Entiende los estilos más comunes:
/// - Acordes en una línea arriba de la letra (cada acorde sobre la letra de su columna).
/// - Acordes entre corchetes dentro de la letra: `[G]Hola [D]mundo` (también ChordPro).
/// - Líneas solo de acordes (`INTRO: G D Em C` o `G D Em C`).
/// - Encabezados como `Coro`, `Estrofa 1:`, `(Estribillo x2)` → indicación.
/// - Acordes en Do-Re-Mi (`Do`, `Sol7`, `Lam`, `Fa#m`) → se guardan como letras (`C`, `G7`, `Am`, `F#m`).
/// - `Cejilla 2`, `Capo 2`, `{capo: 2}`, `{key: G}`, `{title: …}`.
public enum PastedSong {
    public struct Result: Equatable, Sendable {
        public var title: String?
        public var capo: Int?
        public var key: String?
        public var blocks: [SongBlock]
    }

    static let labels = ["INTRO", "OUTRO", "OUT", "SOLO", "PUENTE", "ESTRIBILLO", "CORO", "INTERLUDIO",
                         "FINAL", "ESTROFA", "PRECORO", "PRE-CORO", "VERSO", "INSTRUMENTAL", "TAG", "PUENTE MUSICAL"]

    public static func parse(_ text: String) -> Result {
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .components(separatedBy: "\n")
            .map(expandTabs)
            .map { $0.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) }

        var result = Result(title: nil, capo: nil, key: nil, blocks: [])

        // Metadatos: cejilla y directivas ChordPro de título, tono y cejilla.
        lines = lines.compactMap { line -> String? in
            let t = line.trimmingCharacters(in: .whitespaces)
            if let capo = capoValue(t) {
                if result.capo == nil { result.capo = capo }
                return nil
            }
            if let directive = chordProDirective(t) {
                let value = directive.value
                switch directive.name {
                case "title", "t":
                    if result.title == nil, !value.isEmpty { result.title = value }
                    return nil
                case "key":
                    if let k = Key.parse(latinToLetters(value)) { result.key = k.name() }
                    return nil
                case "capo":
                    if let n = Int(value) { result.capo = n }
                    return nil
                case "comment", "c", "ci", "comment_italic", "cb", "comment_box":
                    return value.isEmpty ? nil : "(\(value))"
                case "start_of_chorus", "soc":
                    return value.isEmpty ? "(Coro)" : "(\(value))"
                case "start_of_bridge", "sob":
                    return value.isEmpty ? "(Puente)" : "(\(value))"
                case "start_of_verse", "sov":
                    return value.isEmpty ? nil : "(\(value))"
                default:
                    // subtitle, artist, tempo, end_of_…: no se muestran.
                    return nil
                }
            }
            return line
        }

        // Título: la primera línea, si no es de acordes y va sola (seguida de una línea en blanco).
        if result.title == nil {
            if let first = lines.firstIndex(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                let candidate = lines[first].trimmingCharacters(in: .whitespaces)
                let next = first + 1 < lines.count ? lines[first + 1] : ""
                if next.trimmingCharacters(in: .whitespaces).isEmpty, candidate.count <= 70,
                   !isChordLine(candidate), !candidate.contains("["), labelLine(candidate) == nil,
                   directiveLine(candidate) == nil {
                    result.title = candidate
                    lines.removeSubrange(0...first)
                }
            }
        }

        // Bloques separados por líneas en blanco.
        var rawBlocks: [[String]] = []
        var buffer: [String] = []
        for line in lines {
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                if !buffer.isEmpty { rawBlocks.append(buffer); buffer = [] }
            } else {
                buffer.append(line)
            }
        }
        if !buffer.isEmpty { rawBlocks.append(buffer) }

        for raw in rawBlocks {
            var items: [SongLine] = []
            var k = 0
            while k < raw.count {
                let line = raw[k]
                let next = k + 1 < raw.count ? raw[k + 1] : nil
                if let item = labelLine(line) {
                    items.append(item)
                    k += 1
                    continue
                }
                if let directive = directiveLine(line) {
                    items.append(.directive(text: directive))
                    k += 1
                    continue
                }
                if hasBracketChords(line) {
                    items.append(bracketLine(line))
                    k += 1
                    continue
                }
                if isChordLine(line) {
                    if let next, !isChordLine(next), labelLine(next) == nil, directiveLine(next) == nil,
                       !hasBracketChords(next) {
                        items.append(merge(chordLine: line, lyric: next))
                        k += 2
                    } else {
                        let chords = chordTokens(line).map(\.chord)
                        items.append(.instrumental(label: nil, chords: chords, text: chords.joined(separator: " ")))
                        k += 1
                    }
                    continue
                }
                items.append(.lyric(text: line.trimmingCharacters(in: .whitespaces), chords: []))
                k += 1
            }
            guard !items.isEmpty else { continue }
            var label: String?
            if items.count == 1, case let .instrumental(l, _, _) = items[0] { label = l }
            result.blocks.append(SongBlock(label: label, lines: items))
        }
        return result
    }

    // MARK: Líneas

    /// Une una línea de acordes con la letra de abajo: cada acorde va a la letra de su columna.
    static func merge(chordLine: String, lyric: String) -> SongLine {
        let indent = lyric.prefix { $0 == " " }.count
        let text = lyric.trimmingCharacters(in: .whitespaces)
        let chords = chordTokens(chordLine).map { token in
            PositionedChord(pos: min(max(token.column - indent, 0), text.count), chord: token.chord)
        }
        return .lyric(text: text, chords: chords)
    }

    static func bracketLine(_ line: String) -> SongLine {
        let parsed = SongText.line(from: line.trimmingCharacters(in: .whitespaces))
        guard case let .lyric(text, chords) = parsed else { return parsed }
        let converted = chords.map { PositionedChord(pos: $0.pos, chord: ChordToken.normalized(latinToLetters($0.chord))) }
        if text.trimmingCharacters(in: .whitespaces).isEmpty {
            // Solo acordes entre corchetes: línea instrumental.
            let names = converted.map(\.chord)
            return .instrumental(label: nil, chords: names, text: names.joined(separator: " "))
        }
        return .lyric(text: text, chords: converted)
    }

    /// `INTRO: A E D`, `Coro:` o `CORO`.
    static func labelLine(_ line: String) -> SongLine? {
        let t = line.trimmingCharacters(in: .whitespaces)
        let upper = t.uppercased()
        for label in labels.sorted(by: { $0.count > $1.count }) {
            guard upper.hasPrefix(label) else { continue }
            var rest = t.dropFirst(label.count)
            // "Estrofa 2", "Coro final"…: un número o una palabra corta antes de los dos puntos.
            let number = rest.prefix { $0 == " " || $0.isNumber }
            rest = rest.dropFirst(number.count)
            let name = (label + number).trimmingCharacters(in: .whitespaces)
            if rest.hasPrefix(":") {
                let content = rest.dropFirst().trimmingCharacters(in: .whitespaces)
                if content.isEmpty { return .directive(text: name.capitalized(with: Locale(identifier: "es"))) }
                if isChordLine(content) {
                    let chords = chordTokens(content).map(\.chord)
                    return .instrumental(label: name, chords: chords, text: "\(name): " + chords.joined(separator: " "))
                }
                return nil
            }
            if rest.trimmingCharacters(in: .whitespaces).isEmpty {
                return .directive(text: name.capitalized(with: Locale(identifier: "es")))
            }
        }
        return nil
    }

    /// `(Coro x2)`, `[Estribillo]`: indicaciones.
    static func directiveLine(_ line: String) -> String? {
        let t = line.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("("), t.hasSuffix(")"), t.count > 2 {
            let inner = t.dropFirst().dropLast()
            if !inner.contains("("), !inner.contains(")"), !isChordLine(String(inner)) { return t }
        }
        if t.hasPrefix("["), t.hasSuffix("]"), t.count > 2 {
            let inner = String(t.dropFirst().dropLast())
            if !inner.contains("["), !inner.contains("]"), !isChordToken(inner) {
                return "(\(inner))"
            }
        }
        return nil
    }

    static func hasBracketChords(_ line: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: "\\[([^\\[\\]\\s]+)\\]") else { return false }
        let range = NSRange(line.startIndex..., in: line)
        return regex.matches(in: line, range: range).contains { match in
            guard let r = Range(match.range(at: 1), in: line) else { return false }
            return isChordToken(String(line[r]))
        }
    }

    // MARK: Acordes

    struct Token: Equatable {
        var column: Int
        var chord: String
    }

    private static let filler = try! NSRegularExpression(
        pattern: "^(?:-+|–|—|/|\\||\\(?x\\d+\\)?|\\(|\\)|…|\\.\\.\\.|%)$", options: [.caseInsensitive])

    static func isFiller(_ token: String) -> Bool {
        filler.firstMatch(in: token, range: NSRange(token.startIndex..., in: token)) != nil
    }

    /// Una línea donde todo (salvo separadores como `-` o `x2`) son acordes.
    public static func isChordLine(_ line: String) -> Bool {
        let tokens = line.split(whereSeparator: { $0 == " " }).map(String.init).filter { !isFiller($0) }
        return !tokens.isEmpty && tokens.allSatisfy(isChordToken)
    }

    static func isChordToken(_ token: String) -> Bool {
        ChordToken.isChord(ChordToken.normalized(latinToLetters(trimParens(token))))
    }

    /// Acordes de una línea con la columna donde empieza cada uno.
    static func chordTokens(_ line: String) -> [Token] {
        var tokens: [Token] = []
        var column = 0
        var current = ""
        var start = 0
        func flush() {
            if !current.isEmpty, !isFiller(current) {
                let name = ChordToken.normalized(latinToLetters(trimParens(current)))
                if ChordToken.isChord(name) { tokens.append(Token(column: start, chord: name)) }
            }
            current = ""
        }
        for ch in line {
            if ch == " " {
                flush()
            } else {
                if current.isEmpty { start = column }
                current.append(ch)
            }
            column += 1
        }
        flush()
        return tokens
    }

    private static func trimParens(_ token: String) -> String {
        var t = token
        if t.hasPrefix("("), !t.dropFirst().contains("(") { t.removeFirst() }
        if t.hasSuffix(")"), !t.contains("(") { t.removeLast() }
        return t
    }

    private static let latinRoots: [(latin: String, letter: String)] = [
        ("Sol", "G"), ("Do", "C"), ("Re", "D"), ("Mi", "E"), ("Fa", "F"), ("La", "A"), ("Si", "B"),
    ]

    /// `Sol7` → `G7`, `Lam` → `Am`, `Fa#m/Do#` → `F#m/C#`. Lo que no está en Do-Re-Mi queda igual.
    public static func latinToLetters(_ chord: String) -> String {
        guard let first = chord.first, "DRMFLS".contains(first), !ChordToken.isChord(chord) else { return chord }
        var out = ""
        var rest = Substring(chord)
        var atRoot = true
        while !rest.isEmpty {
            if atRoot, let root = latinRoots.first(where: { rest.hasPrefix($0.latin) }) {
                out += root.letter
                rest = rest.dropFirst(root.latin.count)
                atRoot = false
                continue
            }
            let c = rest.removeFirst()
            out.append(c)
            atRoot = c == "/"
        }
        return out
    }

    // MARK: Metadatos

    static func capoValue(_ line: String) -> Int? {
        let pattern = "^(?:cejilla|capo|capotraste)\\s*(?:en\\s*(?:el\\s*)?)?(?:traste\\s*)?:?\\s*(\\d{1,2})"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let r = Range(m.range(at: 1), in: line) else { return nil }
        // Solo si la línea no sigue con letra de canción.
        guard line.count <= 30 else { return nil }
        return Int(line[r])
    }

    static func chordProDirective(_ line: String) -> (name: String, value: String)? {
        guard line.hasPrefix("{"), line.hasSuffix("}") else { return nil }
        let inner = line.dropFirst().dropLast()
        let parts = inner.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let name = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
        guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0 == "_" }) else { return nil }
        let value = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        return (name, value)
    }

    /// Los tabuladores se cambian por espacios hasta la siguiente columna múltiplo de 8,
    /// para que los acordes sigan sobre la misma letra.
    static func expandTabs(_ line: String) -> String {
        guard line.contains("\t") else { return line }
        var out = ""
        for ch in line {
            if ch == "\t" {
                let spaces = 8 - out.count % 8
                out += String(repeating: " ", count: spaces)
            } else {
                out.append(ch)
            }
        }
        return out
    }
}
