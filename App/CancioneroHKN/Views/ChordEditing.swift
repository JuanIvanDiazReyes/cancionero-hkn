import CancioneroCore
import SwiftUI

/// La letra de una línea con cada letra tocable, para poner o mover acordes justo donde van.
/// Los acordes se ven encima de su letra; tocar uno lo selecciona.
struct TapToPlaceLyric: View {
    let text: String
    /// Acordes ya en el tono que se ve, en el mismo orden que en la línea.
    let chords: [PositionedChord]
    let selected: Int?
    let fontSize: Double
    let onTapPosition: (Int) -> Void
    let onTapChord: (Int) -> Void

    var body: some View {
        let chars = Array(text)
        FlowLayout(lineSpacing: 8) {
            ForEach(Array(Self.words(chars.count, chars).enumerated()), id: \.offset) { _, word in
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(word, id: \.self) { pos in
                        slot(pos, char: pos < chars.count ? String(chars[pos]) : nil)
                    }
                }
            }
        }
    }

    /// Una letra (o el hueco del final) con su acorde encima.
    private func slot(_ pos: Int, char: String?) -> some View {
        let here = chords.indices.filter { chords[$0].pos == pos }
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                if here.isEmpty {
                    Text(" ").font(Theme.chordFont(fontSize)).padding(.vertical, 2)
                }
                ForEach(here, id: \.self) { index in
                    Button { onTapChord(index) } label: {
                        Text(chords[index].chord)
                            .font(Theme.chordFont(fontSize))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(selected == index ? Theme.chord : Theme.chord.opacity(0.12),
                                        in: RoundedRectangle(cornerRadius: 6))
                            .foregroundStyle(selected == index ? Color.white : Theme.chord)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Acorde \(chords[index].chord)")
                }
            }
            .fixedSize()
            Group {
                if let char {
                    Text(char == " " ? "\u{00A0}" : char)
                        .font(Theme.lyricFont(fontSize))
                        .foregroundStyle(Theme.ink)
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: fontSize * 0.6, weight: .bold))
                        .foregroundStyle(Theme.chord)
                        .frame(width: fontSize * 1.1, height: fontSize * 1.2)
                        .background(Theme.chord.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
                        .padding(.leading, 4)
                }
            }
            .frame(minWidth: fontSize * 0.45, alignment: .leading)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Theme.hairline)
                    .frame(height: 1)
                    .padding(.horizontal, 0.5)
            }
            .contentShape(Rectangle())
            .onTapGesture { onTapPosition(pos) }
            .accessibilityLabel(char.map { "Letra \($0)" } ?? "Final de la línea")
            .accessibilityAddTraits(.isButton)
        }
        .fixedSize()
    }

    /// Posiciones agrupadas por palabra (con su espacio), más el hueco del final.
    static func words(_ count: Int, _ chars: [Character]) -> [[Int]] {
        var words: [[Int]] = []
        var current: [Int] = []
        for i in 0..<count {
            current.append(i)
            if chars[i] == " ", i + 1 < count, chars[i + 1] != " " {
                words.append(current)
                current = []
            }
        }
        current.append(count)
        words.append(current)
        return words
    }
}

/// Teclado para armar un acorde con botones: nota, sostenido o bemol, tipo y bajo.
struct ChordKeyboard: View {
    /// El acorde que se está editando, en el tono que se ve.
    let name: String
    let onPick: (String) -> Void

    private var parts: ChordName { ChordName(name) ?? ChordName() }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(ChordName.roots, id: \.self) { root in
                    key(root, isOn: parts.root == root, wide: true) { pick { $0.root = root } }
                }
            }
            HStack(spacing: 6) {
                key("♮", isOn: parts.accidental.isEmpty) { pick { $0.accidental = "" } }
                key("♯", isOn: parts.accidental == "#") { pick { $0.accidental = "#" } }
                key("♭", isOn: parts.accidental == "b") { pick { $0.accidental = "b" } }
                Spacer(minLength: 4)
                Menu {
                    Button("Sin bajo") { pick { $0.bass = nil } }
                    ForEach(ChordName.basses, id: \.self) { bass in
                        Button("/" + bass) { pick { $0.bass = bass } }
                    }
                } label: {
                    Text(parts.bass.map { "/" + $0 } ?? "/ bajo")
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .padding(.horizontal, 12)
                        .frame(height: 38)
                        .background(parts.bass == nil ? Theme.chord.opacity(0.08) : Theme.chord,
                                    in: RoundedRectangle(cornerRadius: 9))
                        .foregroundStyle(parts.bass == nil ? Theme.chord : .white)
                }
            }
            FlowLayout(lineSpacing: 6) {
                ForEach(ChordName.qualities, id: \.self) { quality in
                    key(quality.isEmpty ? "Mayor" : quality, isOn: parts.quality == quality) {
                        pick { $0.quality = quality }
                    }
                    .padding(.trailing, 6)
                }
            }
        }
    }

    private func pick(_ change: (inout ChordName) -> Void) {
        var p = parts
        change(&p)
        onPick(p.name)
    }

    private func key(_ title: String, isOn: Bool, wide: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .frame(maxWidth: wide ? .infinity : nil)
                .padding(.horizontal, wide ? 0 : 12)
                .frame(height: 38)
                .background(isOn ? Theme.chord : Theme.chord.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
                .foregroundStyle(isOn ? Color.white : Theme.chord)
        }
        .buttonStyle(.plain)
    }
}

/// Lugar donde se va a agregar una estrofa (antes de la estrofa `index`).
struct StanzaSlot: Identifiable {
    let index: Int
    var id: Int { index }
}

/// Escribir una o varias estrofas nuevas, con los acordes entre corchetes.
struct NewStanzaSheet: View {
    let onAdd: ([SongBlock]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    private var blocks: [SongBlock] { SongText.blocks(from: text) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextEditor(text: $text)
                        .font(.system(size: 16, design: .monospaced))
                        .autocorrectionDisabled()
                        .scrollContentBackground(.hidden)
                        .focused($focused)
                        .frame(minHeight: 160)
                        .padding(8)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.hairline))
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("Escribe la letra de la estrofa.\nPuedes poner acordes así: [G]Hola [D]mundo")
                                    .font(.system(size: 16, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .padding(16)
                                    .allowsHitTesting(false)
                            }
                        }
                    VStack(alignment: .leading, spacing: 6) {
                        helpRow("[G]Hola [D/F#]mundo", "acorde sobre la sílaba que sigue")
                        helpRow("| INTRO: G D Em C", "línea solo de acordes")
                        helpRow("> (CORO X2)", "indicación")
                        helpRow("línea en blanco", "separa estrofas")
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.chord.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    if !blocks.isEmpty {
                        Text("VISTA PREVIA")
                            .font(.caption.weight(.bold))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                                BlockView(block: block, blockIndex: index, fontSize: 17, showChords: true,
                                          annotations: [:], isAnnotating: false,
                                          onTapLine: { _ in }, onDelete: { _ in })
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.paper, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline))
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Agregar estrofa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Agregar") {
                        onAdd(blocks)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(blocks.isEmpty)
                }
            }
            .onAppear { focused = true }
            .interactiveDismissDisabled(!text.isEmpty)
        }
    }

    private func helpRow(_ example: String, _ meaning: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(example)
                .font(.system(.footnote, design: .monospaced).weight(.semibold))
                .foregroundStyle(Theme.chord)
            Text(meaning)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

/// Botón discreto entre estrofas (modo Editar) para agregar una estrofa ahí.
struct AddStanzaButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Agregar estrofa", systemImage: "plus")
                .font(.footnote.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .foregroundStyle(Theme.chord)
                .background {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Theme.chord.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                }
        }
        .buttonStyle(.plain)
        .padding(.top, -8)
    }
}
