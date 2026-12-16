import CancioneroCore
import SwiftUI

/// Anotaciones de una línea, ya agrupadas por tipo.
struct LineMarks {
    struct VoiceMark { let record: AnnotationRecord; let voice: Voice; let detail: VoiceMarkDetail }
    struct InstrumentMark { let record: AnnotationRecord; let instrument: Instrument; let cue: InstrumentCue }
    struct StickerMark { let record: AnnotationRecord; let sticker: Sticker }

    /// Franja a la izquierda (la más reciente).
    var stripe: VoiceMark?
    /// Marcatextos y subrayados, en el orden en que se pusieron.
    var textMarks: [VoiceMark] = []
    var instruments: [InstrumentMark] = []
    var stickers: [StickerMark] = []
    var notes: [AnnotationRecord] = []
    var melodies: [AnnotationRecord] = []

    init(_ records: [AnnotationRecord]) {
        for r in records.sorted(by: { $0.createdAt < $1.createdAt }) {
            switch r.kind {
            case .voice:
                guard let v = Voice(rawValue: r.value) else { break }
                let mark = VoiceMark(record: r, voice: v, detail: VoiceMarkDetail(r.detail))
                if mark.detail.style == .stripe { stripe = mark } else { textMarks.append(mark) }
            case .instrument:
                if let i = Instrument.find(r.value) {
                    instruments.append(InstrumentMark(record: r, instrument: i,
                                                      cue: r.detail.flatMap(InstrumentCue.init(rawValue:)) ?? .enters))
                }
            case .sticker:
                if let st = Sticker.find(r.value) { stickers.append(StickerMark(record: r, sticker: st)) }
            case .note:
                notes.append(r)
            case .melody:
                melodies.append(r)
            case nil:
                break
            }
        }
    }

    var isEmpty: Bool {
        stripe == nil && textMarks.isEmpty && instruments.isEmpty && stickers.isEmpty && notes.isEmpty && melodies.isEmpty
    }

    /// Marcas para pintar sobre las letras de `text`.
    func textMarks(for text: String) -> [TextMark] {
        textMarks.map { TextMark(range: $0.detail.characterRange(in: text), color: Theme.voice($0.voice),
                                 style: $0.detail.style) }
    }
}

/// Marcatextos o subrayado sobre unas letras de la línea.
struct TextMark: Hashable {
    let range: Range<Int>
    let color: Color
    let style: VoiceStyle
}

/// Un bloque de la canción (estrofa, coro, INTRO…) con sus anotaciones.
struct BlockView: View {
    let block: SongBlock
    let blockIndex: Int
    let fontSize: Double
    let showChords: Bool
    let annotations: [LineAnchor: [AnnotationRecord]]
    let isAnnotating: Bool
    var isEditing = false
    let onTapLine: (LineAnchor) -> Void
    let onDelete: (AnnotationRecord) -> Void
    @Environment(\.onTapChord) private var onTapChord

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(block.lines.enumerated()), id: \.offset) { index, line in
                let anchor = LineAnchor(block: blockIndex, line: index)
                let marks = LineMarks(annotations[anchor] ?? [])
                LineRow(marks: marks, fontSize: fontSize,
                        isAnnotating: isAnnotating, isEditing: isEditing, onDelete: onDelete) {
                    lineView(line, marks: marks.textMarks(for: line.displayText))
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if isAnnotating || isEditing { onTapLine(anchor) }
                }
            }
        }
    }

    @ViewBuilder
    private func lineView(_ line: SongLine, marks: [TextMark]) -> some View {
        switch line {
        case let .lyric(text, chords):
            ChordLyricLine(text: text, chords: showChords ? chords : [], fontSize: fontSize, marks: marks)
        case let .instrumental(label, chords, text):
            HStack(alignment: .center, spacing: 10) {
                SectionTag(text: label ?? "Instrumental", fontSize: fontSize)
                if showChords {
                    if label != nil, let onTapChord {
                        // Cada acorde por separado para poder tocarlo.
                        FlowLayout(lineSpacing: 4) {
                            ForEach(Array(chords.enumerated()), id: \.offset) { _, chord in
                                Text(chord + "   ")
                                    .font(Theme.chordFont(fontSize))
                                    .foregroundStyle(Theme.chord)
                                    .chordTap(chord, onTapChord)
                            }
                        }
                    } else {
                        Text(label == nil ? text : chords.joined(separator: "   "))
                            .font(Theme.chordFont(fontSize))
                            .foregroundStyle(Theme.chord)
                    }
                }
            }
            .padding(.vertical, 2)
            .wholeLineMarks(marks, fontSize: fontSize)
        case let .directive(text):
            Text(text)
                .font(Theme.lyricFont(fontSize * 0.85).italic())
                .foregroundStyle(Theme.secondaryInk)
                .wholeLineMarks(marks, fontSize: fontSize)
        }
    }
}

/// Una línea con la franja de voz a la izquierda, instrumentos e iconos a la derecha
/// y las notas debajo.
private struct LineRow<Content: View>: View {
    let marks: LineMarks
    let fontSize: Double
    let isAnnotating: Bool
    let isEditing: Bool
    let onDelete: (AnnotationRecord) -> Void
    @ViewBuilder let content: Content
    @AppStorage("solfege") private var solfege = true

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 8) {
                Capsule()
                    .fill(marks.stripe.map { Theme.voice($0.voice) } ?? .clear)
                    .frame(width: 4)
                    .contextMenu { if let v = marks.stripe { deleteButton(v.record) } }
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, marks.stripe == nil ? 0 : 3)
                    .padding(.horizontal, marks.stripe == nil ? 0 : 6)
                    .background(marks.stripe.map { Theme.voice($0.voice).opacity(0.09) } ?? .clear,
                                in: RoundedRectangle(cornerRadius: 8))
                    .contextMenu {
                        ForEach(marks.textMarks, id: \.record.id) { mark in
                            Button(role: .destructive) { onDelete(mark.record) } label: {
                                Label("Quitar \(mark.detail.style.title.lowercased()) (\(mark.voice.title))",
                                      systemImage: "trash")
                            }
                        }
                    }
                if !marks.instruments.isEmpty || !marks.stickers.isEmpty {
                    trailingMarks
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            ForEach(marks.notes, id: \.id) { note in
                Label(note.value, systemImage: "note.text")
                    .font(.system(size: fontSize * 0.75, weight: .medium, design: .rounded))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Theme.note, in: RoundedRectangle(cornerRadius: 6))
                    .foregroundStyle(Theme.noteInk)
                    .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                    .padding(.leading, 12)
                    .contextMenu { deleteButton(note) }
            }
            ForEach(marks.melodies, id: \.id) { melody in
                MelodyStaff(items: Melody.parse(melody.value), spacing: max(fontSize * 0.36, 5), solfege: solfege)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.hairline))
                    .padding(.leading, 12)
                    .contextMenu { deleteButton(melody) }
            }
        }
        .overlay(alignment: .leading) {
            if isAnnotating {
                Image(systemName: marks.isEmpty ? "plus.circle" : "ellipsis.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.accent.opacity(marks.isEmpty ? 0.45 : 0.9))
                    .offset(x: -20)
            } else if isEditing {
                Image(systemName: "pencil.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.chord.opacity(0.7))
                    .offset(x: -20)
            }
        }
    }

    private var trailingMarks: some View {
        VStack(alignment: .trailing, spacing: 2) {
            ForEach(marks.instruments, id: \.record.id) { item in
                HStack(spacing: 3) {
                    InstrumentIcon(instrument: item.instrument, size: fontSize * 0.75)
                    Image(systemName: item.cue == .enters ? "arrow.right" : "stop.fill")
                        .font(.system(size: fontSize * 0.5, weight: .bold))
                        .foregroundStyle(item.cue == .enters ? Color.green : Color.red)
                }
                .font(.system(size: fontSize * 0.75))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Theme.card, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.hairline))
                .accessibilityLabel("\(item.instrument.name): \(item.cue.title)")
                .contextMenu {
                    Text("\(item.instrument.name) · \(item.cue.title)")
                    deleteButton(item.record)
                }
            }
            ForEach(marks.stickers, id: \.record.id) { item in
                StickerGlyph(sticker: item.sticker, size: fontSize * 0.75)
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel(item.sticker.name)
                    .contextMenu {
                        Text(item.sticker.name)
                        deleteButton(item.record)
                    }
            }
        }
    }

    private func deleteButton(_ record: AnnotationRecord) -> some View {
        Button(role: .destructive) { onDelete(record) } label: {
            Label("Quitar", systemImage: "trash")
        }
    }
}

/// Una línea de letra con cada acorde encima de su sílaba.
/// Las palabras saltan de línea como un texto normal cuando no caben.
/// Las marcas de voz se pintan como marcatextos o subrayado sobre sus letras.
struct ChordLyricLine: View {
    let text: String
    let chords: [PositionedChord]
    let fontSize: Double
    var marks: [TextMark] = []
    @Environment(\.onTapChord) private var onTapChord

    var body: some View {
        let words = ChordLayout.words(text: text, chords: chords)
        let hasChords = !chords.isEmpty
        let starts = Self.pieceStarts(words)
        FlowLayout(lineSpacing: hasChords ? 2 : (marks.isEmpty ? 0 : 3)) {
            ForEach(Array(words.enumerated()), id: \.offset) { w, word in
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(Array(word.pieces.enumerated()), id: \.offset) { p, piece in
                        VStack(alignment: .leading, spacing: 0) {
                            if hasChords {
                                Text(piece.chord.map { $0 + " " } ?? " ")
                                    .font(Theme.chordFont(fontSize))
                                    .foregroundStyle(Theme.chord)
                                    .chordTap(piece.chord, onTapChord)
                            }
                            lyric(piece.text, start: starts[w][p])
                        }
                        .fixedSize()
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    /// El texto de un trozo, partido donde empiezan o terminan las marcas.
    @ViewBuilder
    private func lyric(_ piece: String, start: Int) -> some View {
        if marks.isEmpty || piece.isEmpty {
            Text(piece.isEmpty ? " " : piece)
                .font(Theme.lyricFont(fontSize))
                .foregroundStyle(Theme.ink)
        } else {
            HStack(spacing: 0) {
                ForEach(Array(segments(piece, start: start).enumerated()), id: \.offset) { _, seg in
                    Text(seg.text)
                        .font(Theme.lyricFont(fontSize))
                        .foregroundStyle(Theme.ink)
                        .markedText(highlight: seg.highlight, underline: seg.underline, fontSize: fontSize)
                }
            }
        }
    }

    private struct Segment {
        var text: String
        var highlight: Color?
        var underline: Color?
    }

    private func segments(_ piece: String, start: Int) -> [Segment] {
        var result: [Segment] = []
        for (i, ch) in piece.enumerated() {
            let pos = start + i
            var highlight: Color?
            var underline: Color?
            // Las marcas más recientes quedan encima.
            for m in marks where m.range.contains(pos) {
                if m.style == .highlight { highlight = m.color } else { underline = m.color }
            }
            if var last = result.last, last.highlight == highlight, last.underline == underline {
                last.text.append(ch)
                result[result.count - 1] = last
            } else {
                result.append(Segment(text: String(ch), highlight: highlight, underline: underline))
            }
        }
        return result
    }

    /// Posición (en letras) donde empieza cada trozo de cada palabra.
    static func pieceStarts(_ words: [ChordWord]) -> [[Int]] {
        var pos = 0
        return words.map { word in
            word.pieces.map { piece in
                defer { pos += piece.text.count }
                return pos
            }
        }
    }
}

private struct MarkedText: ViewModifier {
    let highlight: Color?
    let underline: Color?
    let fontSize: Double
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .background {
                if let highlight {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(highlight.opacity(scheme == .dark ? 0.42 : 0.30))
                        .padding(.vertical, -1)
                }
            }
            .overlay(alignment: .bottom) {
                if let underline {
                    Capsule()
                        .fill(underline)
                        .frame(height: max(2, fontSize * 0.11))
                        .offset(y: max(1.5, fontSize * 0.06))
                }
            }
    }
}

extension View {
    func markedText(highlight: Color?, underline: Color?, fontSize: Double) -> some View {
        modifier(MarkedText(highlight: highlight, underline: underline, fontSize: fontSize))
    }

    /// Marcas de toda la línea en líneas de acordes e indicaciones.
    func wholeLineMarks(_ marks: [TextMark], fontSize: Double) -> some View {
        markedText(highlight: marks.last { $0.style == .highlight }?.color,
                   underline: marks.last { $0.style == .underline }?.color,
                   fontSize: fontSize)
    }
}

/// Coloca las vistas una tras otra y salta de línea cuando no caben.
struct FlowLayout: Layout {
    var lineSpacing: CGFloat = 0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + row.height - size.height),
                                      proposal: .unspecified)
                x += size.width
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            if !row.indices.isEmpty && row.width + size.width > width {
                rows.append(row)
                row = Row()
            }
            row.indices.append(index)
            row.width += size.width
            row.height = max(row.height, size.height)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}

