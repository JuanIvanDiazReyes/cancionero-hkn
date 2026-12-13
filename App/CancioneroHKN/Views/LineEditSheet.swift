import CancioneroCore
import SwiftUI

/// Editar una línea: cambiar, mover, añadir o quitar acordes y corregir la letra.
/// También inserta una línea nueva debajo o borra la línea.
/// Los acordes se ven en el tono elegido y se guardan en el tono original.
struct LineEditSheet: View {
    let original: SongLine
    /// Acordes de la canción, ya en el tono que se ve, para elegir rápido.
    let suggestions: [String]
    let display: (String) -> String
    let toOriginal: (String) -> String
    let onSave: (SongLine) -> Void
    /// Guarda esta línea y pone `new` debajo (ya en el tono original).
    var onInsertBelow: ((_ edited: SongLine, _ new: SongLine) -> Void)?
    var onDeleteLine: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var line: SongLine
    @State private var text: String
    @State private var selected: Int?
    @State private var chordName = ""
    @State private var newLineText = ""
    @State private var newLineKind: NewLineKind = .lyric
    @State private var confirmDelete = false
    @AppStorage("fontSize") private var fontSize: Double = 18

    enum NewLineKind: String, CaseIterable, Identifiable {
        case lyric, chords, directive
        var id: Self { self }
        var title: String {
            switch self {
            case .lyric: return "Letra"
            case .chords: return "Solo acordes"
            case .directive: return "Indicación"
            }
        }
        var placeholder: String {
            switch self {
            case .lyric: return "Escribe la letra (puedes poner [G] acordes)"
            case .chords: return "INTRO: G D Em C"
            case .directive: return "(CORO X2)"
            }
        }
    }

    init(line: SongLine, suggestions: [String], display: @escaping (String) -> String,
         toOriginal: @escaping (String) -> String, onSave: @escaping (SongLine) -> Void,
         onInsertBelow: ((SongLine, SongLine) -> Void)? = nil, onDeleteLine: (() -> Void)? = nil) {
        self.original = line
        self.suggestions = suggestions
        self.display = display
        self.toOriginal = toOriginal
        self.onSave = onSave
        self.onInsertBelow = onInsertBelow
        self.onDeleteLine = onDeleteLine
        _line = State(initialValue: line)
        _text = State(initialValue: line.displayText)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    preview
                    if case .directive = line {
                        EmptyView()
                    } else {
                        chordsSection
                        if selected != nil { selectedChordSection }
                    }
                    textSection
                    if onInsertBelow != nil || onDeleteLine != nil { lineSection }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Editar línea")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        onSave(line)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(line == original)
                }
            }
        }
        .presentationDetents([.large, .medium])
        .confirmationDialog("¿Eliminar esta línea?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Eliminar línea", role: .destructive) {
                onDeleteLine?()
                dismiss()
            }
        } message: {
            Text("También se quitan sus anotaciones.")
        }
    }

    // MARK: Vista previa

    private var preview: some View {
        Group {
            switch line {
            case let .lyric(lyric, chords):
                VStack(alignment: .leading, spacing: 10) {
                    TapToPlaceLyric(text: lyric,
                                    chords: chords.map { PositionedChord(pos: $0.pos, chord: display($0.chord)) },
                                    selected: selected, fontSize: max(min(fontSize, 26), 20),
                                    onTapPosition: tapPosition,
                                    onTapChord: { index in
                                        selected = selected == index ? nil : index
                                        chordName = display(chords[index].chord)
                                    })
                    Label(selected == nil
                          ? "Toca una letra para poner un acorde ahí."
                          : "Toca otra letra para mover el acorde, o tócalo para soltarlo.",
                          systemImage: "hand.tap")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            case let .instrumental(_, chords, _):
                Text(chords.map(display).joined(separator: "   "))
                    .font(Theme.chordFont(min(fontSize, 24)))
                    .foregroundStyle(Theme.chord)
            case let .directive(t):
                Text(t).font(Theme.lyricFont(17).italic()).foregroundStyle(Theme.secondaryInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.paper, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline))
    }

    // MARK: Acordes

    private var chordNames: [String] {
        switch line {
        case let .lyric(_, chords): return chords.map { display($0.chord) }
        case let .instrumental(_, chords, _): return chords.map(display)
        case .directive: return []
        }
    }

    private var chordsSection: some View {
        section(chordNames.isEmpty ? "Acordes · todavía no hay" : "Acordes · toca uno para cambiarlo") {
            FlowLayout(lineSpacing: 8) {
                ForEach(Array(chordNames.enumerated()), id: \.offset) { index, name in
                    Button {
                        selected = selected == index ? nil : index
                        chordName = name
                    } label: {
                        VStack(spacing: 2) {
                            Text(name)
                                .font(.system(.headline, design: .rounded))
                            if case let .lyric(lyric, chords) = line {
                                Text(syllable(in: lyric, at: chords[index].pos))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(selected == index ? Theme.chord : Theme.chord.opacity(0.12),
                                    in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(selected == index ? Color.white : Theme.chord)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 8)
                }
                Button { addNew() } label: {
                    Label(isLyric ? "Al final" : "Añadir", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 13)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.hairline))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var isLyric: Bool {
        if case .lyric = line { return true }
        return false
    }

    /// Nombre para un acorde nuevo: el último elegido o el primero de la canción.
    private var newChordName: String {
        let typed = chordName.trimmingCharacters(in: .whitespaces)
        return typed.isEmpty ? (suggestions.first ?? "C") : typed
    }

    private func addNew() {
        if case let .lyric(lyric, _) = line { add(at: lyric.count) } else { add(at: 0) }
    }

    /// Tocar una letra: mueve ahí el acorde seleccionado o pone uno nuevo.
    private func tapPosition(_ pos: Int) {
        guard case let .lyric(_, chords) = line else { return }
        if let index = selected, chords.indices.contains(index) {
            let name = chords[index].chord
            line = line.movingChord(at: index, by: pos - chords[index].pos)
            if case let .lyric(_, moved) = line {
                selected = moved.lastIndex { $0.pos == pos && $0.chord == name }
            }
        } else {
            add(at: pos)
        }
    }

    private func add(at pos: Int) {
        let name = newChordName
        line = line.addingChord(toOriginal(name), at: pos)
        // Selecciona el acorde nuevo para cambiarle el nombre.
        if case let .lyric(_, chords) = line {
            selected = chords.lastIndex { $0.pos == pos }
        } else {
            selected = line.chordCount - 1
        }
        chordName = name
    }

    private var selectedChordSection: some View {
        section("Acorde seleccionado") {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    TextField("Acorde", text: $chordName)
                        .font(.system(.title3, design: .rounded).weight(.semibold))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(applyName)
                    Button("Cambiar", action: applyName)
                        .buttonStyle(.borderedProminent)
                        .disabled(chordName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ChordKeyboard(name: chordName) { name in
                    chordName = name
                    applyName()
                }
                if !suggestions.isEmpty {
                    Text("De esta canción")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(suggestions, id: \.self) { name in
                            Button(name) {
                                chordName = name
                                applyName()
                            }
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Theme.chord.opacity(0.10), in: Capsule())
                            .foregroundStyle(Theme.chord)
                            .buttonStyle(.plain)
                        }
                    }
                }
                HStack(spacing: 10) {
                    if case .lyric = line {
                        moveButton("arrow.left.to.line", "Palabra") { line = line.movingChordByWord(at: $0, forward: false) }
                        moveButton("chevron.left", "Letra") { line = line.movingChord(at: $0, by: -1) }
                        moveButton("chevron.right", "Letra") { line = line.movingChord(at: $0, by: 1) }
                        moveButton("arrow.right.to.line", "Palabra") { line = line.movingChordByWord(at: $0, forward: true) }
                    }
                    Spacer(minLength: 0)
                    Button(role: .destructive) {
                        if let selected { line = line.removingChord(at: selected) }
                        selected = nil
                    } label: {
                        Image(systemName: "trash")
                            .frame(width: 44, height: 44)
                            .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Quitar acorde")
                }
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    /// Mueve el acorde seleccionado y lo sigue seleccionando aunque cambie de orden.
    private func moveButton(_ symbol: String, _ caption: String, move: @escaping (Int) -> Void) -> some View {
        Button {
            guard let index = selected, case let .lyric(_, before) = line else { return }
            move(index)
            guard case let .lyric(_, after) = line else { return }
            // El acorde movido es el que ya no coincide con ninguno de los otros.
            var others = before
            others.remove(at: index)
            for (i, chord) in after.enumerated() {
                if let j = others.firstIndex(of: chord) {
                    others.remove(at: j)
                } else {
                    selected = i
                    return
                }
            }
        } label: {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.headline)
                Text(caption).font(.caption2)
            }
            .frame(width: 58, height: 44)
            .background(Theme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
            .foregroundStyle(Theme.accent)
        }
        .buttonStyle(.plain)
    }

    private func applyName() {
        guard let selected else { return }
        line = line.replacingChord(at: selected, with: toOriginal(chordName))
    }

    // MARK: Letra

    private var textSection: some View {
        section(textTitle) {
            TextField("Texto", text: $text, axis: .vertical)
                .font(Theme.lyricFont(18))
                .lineLimit(1...4)
                .padding(12)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.hairline))
                .onChange(of: text) {
                    line = line.replacingLyric(with: text.replacingOccurrences(of: "\n", with: " "))
                    selected = nil
                }
            if case .lyric = line {
                Text("Los acordes se quedan sobre sus palabras al corregir la letra.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Línea nueva y borrar

    private var lineSection: some View {
        section("Agregar línea debajo") {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Tipo", selection: $newLineKind) {
                    ForEach(NewLineKind.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                TextField(newLineKind.placeholder, text: $newLineText, axis: .vertical)
                    .font(newLineKind == .lyric ? Theme.lyricFont(17) : .system(.body, design: .rounded))
                    .lineLimit(1...3)
                    .autocorrectionDisabled(newLineKind == .chords)
                    .padding(12)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.hairline))
                if newLineKind == .lyric {
                    Text("Después de insertarla podrás tocar sus letras para ponerle acordes.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    if onDeleteLine != nil {
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("Eliminar esta línea", systemImage: "trash")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                    }
                    Spacer()
                    if onInsertBelow != nil {
                        Button {
                            onInsertBelow?(line, newLine)
                            dismiss()
                        } label: {
                            Label("Insertar", systemImage: "text.insert")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(newLineText.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    /// La línea nueva, con sus acordes pasados al tono original.
    private var newLine: SongLine {
        let text = newLineText.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        switch newLineKind {
        case .directive:
            return .directive(text: text)
        case .chords:
            return SongText.line(from: "| " + text).mappingChords(toOriginal)
        case .lyric:
            let escaped = text.hasPrefix("|") || text.hasPrefix(">") ? "\\" + text : text
            return SongText.line(from: escaped).mappingChords(toOriginal)
        }
    }

    private var textTitle: String {
        switch line {
        case .lyric: return "Letra"
        case .instrumental: return "Texto de la línea de acordes"
        case .directive: return "Indicación"
        }
    }

    // MARK: Ayudas

    private func syllable(in text: String, at pos: Int) -> String {
        let s = String(text.dropFirst(pos).prefix { !$0.isWhitespace }.prefix(6))
        return s.isEmpty ? "fin" : s
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.caption.weight(.bold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
            content()
        }
    }
}
