import Foundation

/// Cambios pequeños sobre una línea con letra: cambiar, mover, añadir o quitar acordes
/// y corregir la letra sin perder los acordes.
public extension SongLine {
    var chordCount: Int {
        switch self {
        case let .lyric(_, chords): return chords.count
        case let .instrumental(_, chords, _): return chords.count
        case .directive: return 0
        }
    }

    /// Texto que se ve (letra, línea de acordes o indicación).
    var displayText: String {
        switch self {
        case let .lyric(text, _): return text
        case let .instrumental(_, _, text): return text
        case let .directive(text): return text
        }
    }

    /// Cambia el nombre del acorde número `index`.
    func replacingChord(at index: Int, with chord: String) -> SongLine {
        let chord = chord.trimmingCharacters(in: .whitespaces)
        guard !chord.isEmpty else { return removingChord(at: index) }
        switch self {
        case .lyric(let text, var chords) where chords.indices.contains(index):
            chords[index].chord = chord
            return .lyric(text: text, chords: chords)
        case .instrumental(_, var chords, _) where chords.indices.contains(index):
            chords[index] = chord
            return .instrumentalLine(label: instrumentalLabel, chords: chords)
        default:
            return self
        }
    }

    func removingChord(at index: Int) -> SongLine {
        switch self {
        case .lyric(let text, var chords) where chords.indices.contains(index):
            chords.remove(at: index)
            return .lyric(text: text, chords: chords)
        case .instrumental(_, var chords, _) where chords.indices.contains(index):
            chords.remove(at: index)
            return .instrumentalLine(label: instrumentalLabel, chords: chords)
        default:
            return self
        }
    }

    /// Mueve un acorde `offset` letras a la izquierda (negativo) o a la derecha.
    func movingChord(at index: Int, by offset: Int) -> SongLine {
        guard case let .lyric(text, chords) = self, chords.indices.contains(index) else { return self }
        var moved = chords
        moved[index].pos = min(max(chords[index].pos + offset, 0), text.count)
        return .lyric(text: text, chords: moved.sortedByPosition())
    }

    /// Mueve un acorde al principio de la palabra anterior o siguiente.
    func movingChordByWord(at index: Int, forward: Bool) -> SongLine {
        guard case let .lyric(text, chords) = self, chords.indices.contains(index) else { return self }
        let starts = SongLine.wordStarts(in: text)
        let pos = chords[index].pos
        let target = forward
            ? starts.first { $0 > pos } ?? text.count
            : starts.last { $0 < pos } ?? 0
        return movingChord(at: index, by: target - pos)
    }

    /// Añade un acorde en la letra `pos` (o al final de una línea de acordes).
    func addingChord(_ chord: String, at pos: Int) -> SongLine {
        let chord = chord.trimmingCharacters(in: .whitespaces)
        guard !chord.isEmpty else { return self }
        switch self {
        case let .lyric(text, chords):
            let p = min(max(pos, 0), text.count)
            return .lyric(text: text, chords: (chords + [PositionedChord(pos: p, chord: chord)]).sortedByPosition())
        case let .instrumental(_, chords, _):
            return .instrumentalLine(label: instrumentalLabel, chords: chords + [chord])
        case .directive:
            return self
        }
    }

    /// Cambia la letra. Los acordes se quedan sobre las mismas palabras cuando es posible.
    func replacingLyric(with newText: String) -> SongLine {
        switch self {
        case let .lyric(oldText, chords):
            let map = SongLine.positionMap(from: Array(oldText), to: Array(newText))
            let moved = chords.map { PositionedChord(pos: map[min($0.pos, map.count - 1)], chord: $0.chord) }
            return .lyric(text: newText, chords: moved.sortedByPosition())
        case .directive:
            return .directive(text: newText)
        case .instrumental:
            return SongText.instrumental(newText)
        }
    }

    /// Cambia el nombre de cada acorde (p. ej. para pasarlo del tono que se ve al original).
    func mappingChords(_ transform: (String) -> String) -> SongLine {
        switch self {
        case let .lyric(text, chords):
            return .lyric(text: text, chords: chords.map { PositionedChord(pos: $0.pos, chord: transform($0.chord)) })
        case let .instrumental(label, chords, text):
            let mapped = chords.map(transform)
            guard mapped != chords else { return self }
            return .instrumental(label: label, chords: mapped,
                                 text: (label.map { "\($0): " } ?? "") + mapped.joined(separator: " "))
        case .directive:
            return self
        }
    }

    private var instrumentalLabel: String? {
        if case let .instrumental(label, _, _) = self { return label }
        return nil
    }

    private static func instrumentalLine(label: String?, chords: [String]) -> SongLine {
        let body = chords.joined(separator: " ")
        return .instrumental(label: label, chords: chords, text: label.map { "\($0): \(body)" } ?? body)
    }

    /// Posición (en letras) de cada palabra, sin los espacios.
    public static func wordRanges(in text: String) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var start: Int?
        for (i, c) in text.enumerated() {
            if c.isWhitespace {
                if let s = start { ranges.append(s..<i); start = nil }
            } else if start == nil {
                start = i
            }
        }
        if let s = start { ranges.append(s..<text.count) }
        return ranges
    }

    static func wordStarts(in text: String) -> [Int] {
        var starts: [Int] = []
        var previous: Character = " "
        for (i, c) in text.enumerated() {
            if !c.isWhitespace && previous.isWhitespace { starts.append(i) }
            previous = c
        }
        return starts
    }

    /// Para cada posición del texto viejo (0...count), su posición en el nuevo,
    /// siguiendo los caracteres que no cambiaron (subsecuencia común más larga).
    static func positionMap(from oldText: [Character], to newText: [Character]) -> [Int] {
        // Sin distinguir mayúsculas: "Te" → "te" sigue siendo la misma palabra.
        let old = oldText.map { $0.lowercased() }, new = newText.map { $0.lowercased() }
        let n = old.count, m = new.count
        var lcs = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                lcs[i][j] = old[i] == new[j] ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
            }
        }
        var map = Array(repeating: 0, count: n + 1)
        var i = 0, j = 0
        while i < n {
            if j < m && old[i] == new[j] {
                map[i] = j
                i += 1; j += 1
            } else if j < m && lcs[i][j + 1] >= lcs[i + 1][j] {
                j += 1
            } else {
                map[i] = j  // carácter borrado: el acorde pasa a lo que sigue
                i += 1
            }
        }
        map[n] = m
        return map
    }
}

private extension Array where Element == PositionedChord {
    func sortedByPosition() -> [PositionedChord] {
        enumerated().sorted { ($0.element.pos, $0.offset) < ($1.element.pos, $1.offset) }.map(\.element)
    }
}

public extension Song {
    func line(at anchor: LineAnchor) -> SongLine? {
        guard blocks.indices.contains(anchor.block),
              blocks[anchor.block].lines.indices.contains(anchor.line) else { return nil }
        return blocks[anchor.block].lines[anchor.line]
    }

    func replacingLine(at anchor: LineAnchor, with line: SongLine) -> Song {
        guard self.line(at: anchor) != nil else { return self }
        var copy = self
        copy.blocks[anchor.block].lines[anchor.line] = line
        return copy
    }

    /// Pone una línea nueva justo debajo de `anchor`.
    func insertingLine(_ line: SongLine, after anchor: LineAnchor) -> Song {
        guard self.line(at: anchor) != nil else { return self }
        var copy = self
        copy.blocks[anchor.block].lines.insert(line, at: anchor.line + 1)
        return copy
    }

    /// Quita una línea; si era la única de su estrofa, quita la estrofa.
    func removingLine(at anchor: LineAnchor) -> Song {
        guard self.line(at: anchor) != nil else { return self }
        var copy = self
        if copy.blocks[anchor.block].lines.count == 1 {
            copy.blocks.remove(at: anchor.block)
        } else {
            copy.blocks[anchor.block].lines.remove(at: anchor.line)
        }
        return copy
    }

    /// Pone estrofas nuevas antes de la estrofa `index` (o al final si `index` es el total).
    func insertingBlocks(_ new: [SongBlock], at index: Int) -> Song {
        var copy = self
        copy.blocks.insert(contentsOf: new, at: min(max(index, 0), blocks.count))
        return copy
    }

    /// Cómo se recorren las anotaciones y los dibujos al quitar una línea.
    func shiftForRemovingLine(at anchor: LineAnchor) -> AnchorShift {
        guard blocks.indices.contains(anchor.block) else { return .none }
        return blocks[anchor.block].lines.count == 1 ? .removeBlock(anchor.block) : .removeLine(anchor)
    }

    /// Una copia independiente para editar sin tocar la original.
    func duplicated(id: String, number: Int) -> Song {
        var copy = self
        copy.id = id
        copy.number = number
        copy.title = title + " (mi versión)"
        copy.album = Song.customAlbum
        return copy
    }

    static let customAlbum = "MIS CANCIONES"
}

/// Cómo cambian las posiciones de las anotaciones (y los dibujos de cada estrofa)
/// cuando se insertan o quitan líneas y estrofas, para que sigan en su sitio.
public enum AnchorShift: Hashable, Sendable {
    case none
    /// Línea nueva debajo de `after`.
    case insertLine(after: LineAnchor)
    case removeLine(LineAnchor)
    /// `count` estrofas nuevas a partir de la posición `at`.
    case insertBlocks(at: Int, count: Int)
    case removeBlock(Int)

    /// La nueva posición, o `nil` si la línea desapareció.
    public func apply(to anchor: LineAnchor) -> LineAnchor? {
        switch self {
        case .none:
            return anchor
        case let .insertLine(after):
            guard anchor.block == after.block, anchor.line > after.line else { return anchor }
            return LineAnchor(block: anchor.block, line: anchor.line + 1)
        case let .removeLine(removed):
            guard anchor.block == removed.block else { return anchor }
            if anchor.line == removed.line { return nil }
            return anchor.line > removed.line ? LineAnchor(block: anchor.block, line: anchor.line - 1) : anchor
        case let .insertBlocks(at, count):
            return anchor.block >= at ? LineAnchor(block: anchor.block + count, line: anchor.line) : anchor
        case let .removeBlock(removed):
            if anchor.block == removed { return nil }
            return anchor.block > removed ? LineAnchor(block: anchor.block - 1, line: anchor.line) : anchor
        }
    }

    /// La nueva posición de una estrofa (para los dibujos), o `nil` si desapareció.
    public func apply(toBlock block: Int) -> Int? {
        switch self {
        case .none, .insertLine, .removeLine: return block
        case let .insertBlocks(at, count): return block >= at ? block + count : block
        case let .removeBlock(removed):
            if block == removed { return nil }
            return block > removed ? block - 1 : block
        }
    }
}
