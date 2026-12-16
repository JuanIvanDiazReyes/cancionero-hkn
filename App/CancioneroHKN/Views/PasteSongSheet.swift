import CancioneroCore
import SwiftUI

/// Pegar una canción copiada de una web, WhatsApp o un PDF (acordes arriba de la letra,
/// entre corchetes o en Do-Re-Mi) y convertirla al formato de CTEA, con vista previa.
struct PasteSongSheet: View {
    let onSave: (_ title: String, _ blocks: [SongBlock], _ capo: Int?, _ key: String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var title = ""
    /// El usuario cambió el título: ya no se toma del texto.
    @State private var titleEdited = false
    @State private var showPreview = false

    private var parsed: PastedSong.Result { PastedSong.parse(text) }
    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let result = parsed
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    TextField("Título de la canción", text: Binding(
                        get: { title },
                        set: { title = $0; titleEdited = true }
                    ))
                    .font(.system(.title3, design: .serif).weight(.bold))
                    .padding(12)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.hairline))
                    Picker("Vista", selection: $showPreview) {
                        Text("Texto pegado").tag(false)
                        Text("Vista previa").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if !text.isEmpty { summary(result) }
                }
                .padding([.horizontal, .top])
                .padding(.bottom, 10)

                if showPreview {
                    preview(result)
                } else if text.isEmpty {
                    emptyState
                } else {
                    TextEditor(text: $text)
                        .font(.system(size: 15, design: .monospaced))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .scrollContentBackground(.hidden)
                        .padding(.horizontal, 12)
                        .background(Theme.card)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Pegar canción")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        onSave(trimmedTitle, result.blocks, result.capo, result.key)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(trimmedTitle.isEmpty || result.blocks.isEmpty)
                }
            }
            .onChange(of: text) {
                if !titleEdited { title = parsed.title ?? "" }
            }
            .interactiveDismissDisabled(!text.isEmpty)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(Theme.accent)
            Text("Copia la canción con sus acordes y pégala aquí")
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            Text("Sirve con acordes arriba de la letra, entre corchetes como [G] o en Do-Re-Mi. Revisa la vista previa antes de guardar.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryInk)
                .multilineTextAlignment(.center)
            PasteButton(payloadType: String.self) { strings in
                if let first = strings.first { text = first }
            }
            .buttonBorderShape(.capsule)
            .tint(Theme.accent)
            Button("Escribir o pegar a mano") { text = " " }
                .font(.subheadline)
            Spacer()
        }
        .padding(30)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func summary(_ result: PastedSong.Result) -> some View {
        let lines = result.blocks.flatMap(\.lines)
        let chords = lines.reduce(0) { n, line in
            if case let .lyric(_, c) = line { return n + c.count }
            if case let .instrumental(_, c, _) = line { return n + c.count }
            return n
        }
        var parts = ["\(result.blocks.count) \(result.blocks.count == 1 ? "estrofa" : "estrofas")",
                     "\(chords) acordes"]
        if let capo = result.capo, capo > 0 { parts.append("cejilla \(capo)") }
        if let key = result.key { parts.append("tono \(key)") }
        return HStack(spacing: 8) {
            Image(systemName: chords > 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(chords > 0 ? Color.green : Color.orange)
            Text(chords > 0 ? parts.joined(separator: " · ")
                 : "No encontré acordes. Revisa que vayan en su propia línea, arriba de la letra.")
                .font(.footnote)
                .foregroundStyle(Theme.secondaryInk)
            Spacer(minLength: 0)
        }
    }

    private func preview(_ result: PastedSong.Result) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(Array(result.blocks.enumerated()), id: \.offset) { index, block in
                    BlockView(block: block, blockIndex: index, fontSize: 17, showChords: true,
                              annotations: [:], isAnnotating: false,
                              onTapLine: { _ in }, onDelete: { _ in })
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.paper)
    }
}
