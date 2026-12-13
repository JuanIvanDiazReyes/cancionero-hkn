import CancioneroCore
import SwiftUI

/// Hoja para anotar una línea: voz, instrumento, icono musical, nota o melodía.
struct AnnotationSheet: View {
    let lineText: String
    let existing: [AnnotationRecord]
    let onDelete: (AnnotationRecord) -> Void
    let onDeleteAll: () -> Void
    /// Pone (o quita, si ya está igual) una marca de voz.
    let onVoice: (Voice, VoiceMarkDetail) -> Void
    let onInstrument: (Instrument, InstrumentCue) -> Void
    let onSticker: (Sticker) -> Void
    let onNote: (String) -> Void
    let onMelody: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var cue: InstrumentCue = .enters
    @State private var noteText = ""
    @State private var melodyText = ""
    @AppStorage("solfege") private var solfege = true
    @AppStorage("voiceStyle") private var styleRaw = VoiceStyle.stripe.rawValue
    /// Palabras elegidas para marcar; `nil` = toda la línea.
    @State private var wordSelection: ClosedRange<Int>?

    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(lineText)
                        .font(Theme.lyricFont(17).italic())
                        .foregroundStyle(Theme.secondaryInk)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Theme.paper, in: RoundedRectangle(cornerRadius: 12))

                    if !existing.isEmpty {
                        section("En esta línea") {
                            VStack(spacing: 0) {
                                ForEach(existing, id: \.id) { record in
                                    HStack(spacing: 12) {
                                        ExistingMarkIcon(record: record)
                                            .frame(width: 28)
                                        Text(describe(record))
                                            .font(.subheadline)
                                            .lineLimit(2)
                                        Spacer()
                                        Button(role: .destructive) { onDelete(record) } label: {
                                            Image(systemName: "trash")
                                                .foregroundStyle(.red)
                                                .padding(8)
                                                .background(Color.red.opacity(0.1), in: Circle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("Eliminar \(describe(record))")
                                    }
                                    .padding(.vertical, 8)
                                    if record.id != existing.last?.id { Divider() }
                                }
                            }
                            .padding(.horizontal, 12)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                            Button(role: .destructive, action: onDeleteAll) {
                                Label("Eliminar todo de esta línea", systemImage: "trash")
                                    .font(.footnote.weight(.semibold))
                            }
                        }
                    }

                    section("¿Quién canta?") {
                        stylePicker
                        if style != .stripe && words.count > 1 { wordPicker }
                        HStack(spacing: 10) {
                            ForEach(Voice.allCases, id: \.self) { voice in
                                let isOn = hasMark(voice)
                                Button {
                                    onVoice(voice, detail)
                                    dismiss()
                                } label: {
                                    Label(voice.title, systemImage: isOn ? "checkmark.circle.fill" : "circle.fill")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                        .background(Theme.voice(voice).opacity(isOn ? 0.25 : 0.12),
                                                    in: RoundedRectangle(cornerRadius: 12))
                                        .overlay(RoundedRectangle(cornerRadius: 12)
                                            .strokeBorder(Theme.voice(voice), lineWidth: isOn ? 2 : 0))
                                        .foregroundStyle(Theme.voice(voice))
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint(isOn ? "Quita esta marca" : "Marca con \(style.title.lowercased())")
                            }
                        }
                    }

                    section("Instrumento") {
                        Picker("Entra o sale", selection: $cue) {
                            ForEach(InstrumentCue.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(Instrument.all) { instrument in
                                tile(title: instrument.short) {
                                    InstrumentIcon(instrument: instrument, size: 24)
                                } action: {
                                    onInstrument(instrument, cue)
                                    dismiss()
                                }
                            }
                        }
                    }

                    section("Indicaciones") {
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(Sticker.all) { sticker in
                                tile(title: sticker.name) {
                                    StickerGlyph(sticker: sticker, size: 20)
                                        .foregroundStyle(Theme.accent)
                                } action: {
                                    onSticker(sticker)
                                    dismiss()
                                }
                            }
                        }
                    }

                    section("Nota") {
                        TextField("Escribe una nota (p. ej. \"entra el coro suave\")", text: $noteText, axis: .vertical)
                            .lineLimit(1...4)
                            .textFieldStyle(.roundedBorder)
                        Button("Añadir nota") {
                            let text = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !text.isEmpty else { return }
                            onNote(text)
                            dismiss()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    section("Melodía") {
                        TextField("Do Re Mi:8 Mi:8 Fa:2 | Sol", text: $melodyText, axis: .vertical)
                            .lineLimit(1...3)
                            .textFieldStyle(.roundedBorder)
                            .font(.body.monospaced())
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        let items = Melody.parse(melodyText)
                        if !items.isEmpty {
                            MelodyStaff(items: items, spacing: 8, solfege: solfege)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                        }
                        if !melodyText.isEmpty && !Melody.isValid(melodyText) {
                            Label("Hay notas que no entiendo; revisa la ayuda de abajo.", systemImage: "exclamationmark.circle")
                                .font(.footnote)
                                .foregroundStyle(.orange)
                        }
                        DisclosureGroup("Cómo escribir notas") {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("• Notas: Do Re Mi Fa Sol La Si, o C D E F G A B; añade # o b.")
                                Text("• Octava: Do5 es más agudo, Sol3 más grave (Do4 por defecto).")
                                Text("• Duración: :1 redonda, :2 blanca, :4 negra, :8 corchea, :16 semicorchea; un punto al final = con puntillo (Sol:4.).")
                                Text("• - es un silencio y | una barra de compás.")
                            }
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                        }
                        .font(.footnote.weight(.semibold))
                        HStack {
                            Toggle("Nombres en Do Re Mi", isOn: $solfege)
                                .font(.footnote)
                                .fixedSize()
                            Spacer()
                            Button("Añadir melodía") {
                                onMelody(melodyText.trimmingCharacters(in: .whitespacesAndNewlines))
                                dismiss()
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!Melody.isValid(melodyText))
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Anotar línea")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: Voz

    private var style: VoiceStyle { VoiceStyle(rawValue: styleRaw) ?? .stripe }
    private var words: [String] {
        SongLine.wordRanges(in: lineText).map { r in String(Array(lineText)[r]) }
    }
    private var detail: VoiceMarkDetail { VoiceMarkDetail(style: style, words: wordSelection) }

    private func hasMark(_ voice: Voice) -> Bool {
        existing.contains { $0.kind == .voice && $0.value == voice.rawValue && VoiceMarkDetail($0.detail) == detail }
    }

    private var stylePicker: some View {
        HStack(spacing: 8) {
            ForEach(VoiceStyle.allCases, id: \.self) { option in
                Button { styleRaw = option.rawValue } label: {
                    VStack(spacing: 6) {
                        VoiceStyleGlyph(style: option, color: style == option ? Theme.accent : Theme.secondaryInk)
                            .frame(height: 22)
                        Text(option.title)
                            .font(.caption.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(style == option ? Theme.accent : Theme.hairline, lineWidth: style == option ? 2 : 1))
                    .foregroundStyle(style == option ? Theme.accent : Theme.ink)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(style == option ? .isSelected : [])
            }
        }
    }

    /// Elegir unas palabras: se toca la primera y luego la última.
    private var wordPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(wordSelection == nil
                 ? "Toda la línea. Para marcar solo una parte, toca la primera y la última palabra."
                 : "Marcarás solo las palabras resaltadas.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            FlowLayout(lineSpacing: 6) {
                ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                    let selected = wordSelection?.contains(index) ?? false
                    Button { tapWord(index) } label: {
                        Text(word)
                            .font(Theme.lyricFont(16))
                            .foregroundStyle(Theme.ink)
                            .markedText(highlight: selected && style == .highlight ? Theme.accent : nil,
                                        underline: selected && style == .underline ? Theme.accent : nil,
                                        fontSize: 16)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(.plain)
                }
                if wordSelection != nil {
                    Button("Toda la línea") { wordSelection = nil }
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.accent.opacity(0.12), in: Capsule())
                        .foregroundStyle(Theme.accent)
                        .buttonStyle(.plain)
                        .padding(.leading, 4)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.paper, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func tapWord(_ index: Int) {
        if let sel = wordSelection, sel.lowerBound == sel.upperBound, sel.lowerBound != index {
            wordSelection = min(sel.lowerBound, index)...max(sel.lowerBound, index)
        } else if wordSelection == index...index {
            wordSelection = nil
        } else {
            wordSelection = index...index
        }
    }

    private func describe(_ record: AnnotationRecord) -> String {
        switch record.kind {
        case .voice:
            let d = VoiceMarkDetail(record.detail)
            var text = (Voice(rawValue: record.value)?.title ?? record.value) + " · " + d.style.title
            if d.words != nil {
                let r = d.characterRange(in: lineText)
                text += " · «" + String(Array(lineText)[r]) + "»"
            }
            return text
        case .instrument:
            let cue = record.detail.flatMap(InstrumentCue.init(rawValue:)) ?? .enters
            return (Instrument.find(record.value)?.name ?? record.value) + " · " + cue.title
        case .sticker: return Sticker.find(record.value)?.name ?? record.value
        case .note: return "Nota: " + record.value
        case .melody: return "Melodía: " + record.value
        case nil: return record.value
        }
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

    private func tile<Icon: View>(title: String, @ViewBuilder icon: () -> Icon,
                                  action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                icon().frame(height: 28)
                Text(title)
                    .font(.caption2)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .padding(4)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

/// Icono pequeño de una anotación existente.
private struct ExistingMarkIcon: View {
    let record: AnnotationRecord

    var body: some View {
        switch record.kind {
        case .voice:
            VoiceStyleGlyph(style: VoiceMarkDetail(record.detail).style,
                            color: Voice(rawValue: record.value).map(Theme.voice) ?? .gray)
                .frame(height: 18)
        case .instrument:
            if let instrument = Instrument.find(record.value) {
                InstrumentIcon(instrument: instrument, size: 18)
            } else {
                Text("🎵")
            }
        case .sticker:
            if let sticker = Sticker.find(record.value) {
                StickerGlyph(sticker: sticker, size: 15).foregroundStyle(Theme.accent)
            }
        case .melody:
            Image(systemName: "music.quarternote.3").foregroundStyle(Theme.ink)
        case .note, nil:
            Image(systemName: "note.text").foregroundStyle(Theme.noteInk)
        }
    }
}

/// Muestra pequeña de un estilo de marca: franja, marcatextos o subrayado.
struct VoiceStyleGlyph: View {
    let style: VoiceStyle
    let color: Color

    var body: some View {
        switch style {
        case .stripe:
            HStack(spacing: 4) {
                Capsule().fill(color).frame(width: 3.5)
                Text("Aa").font(.system(size: 15, weight: .semibold, design: .serif))
            }
            .fixedSize()
        case .highlight:
            Text("Aa")
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .padding(.horizontal, 3)
                .background(color.opacity(0.32), in: RoundedRectangle(cornerRadius: 3))
        case .underline:
            Text("Aa")
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .overlay(alignment: .bottom) {
                    Capsule().fill(color).frame(height: 2.5).offset(y: 2)
                }
        }
    }
}
