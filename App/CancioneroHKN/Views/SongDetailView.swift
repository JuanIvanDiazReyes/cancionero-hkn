import CancioneroCore
import SwiftData
import SwiftUI
import UIKit

/// Leer: solo la canción. Anotar: tocar una línea para marcarla. Dibujar: lápiz libre.
/// Editar: tocar una línea para cambiar sus acordes o su letra.
enum NotebookMode: String, CaseIterable, Identifiable {
    case read, annotate, draw, edit

    var id: Self { self }
    var title: String {
        switch self {
        case .read: return "Leer"
        case .annotate: return "Anotar"
        case .draw: return "Dibujar"
        case .edit: return "Editar"
        }
    }
    var symbol: String {
        switch self {
        case .read: return "book"
        case .annotate: return "tag"
        case .draw: return "pencil.tip"
        case .edit: return "character.cursor.ibeam"
        }
    }
}

/// Una canción como página de cuaderno: acordes con tono y cejilla ajustables,
/// anotaciones por línea y dibujo a mano. Todo se guarda en el teléfono.
struct SongDetailView: View {
    let song: Song
    /// La lista (favoritas o una lista propia) desde la que se abrió, para ir a la anterior o la siguiente.
    var queue: SongQueue?
    /// Abre otra canción (p. ej. la copia recién duplicada).
    var onOpen: (String) -> Void = { _ in }
    /// La canción se eliminó.
    var onClose: () -> Void = {}

    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Query private var records: [SongSettingsRecord]
    @Query private var annotationRecords: [AnnotationRecord]
    @Query private var drawingRecords: [DrawingRecord]
    @Query private var editRecords: [SongEditRecord]
    @Query private var favoriteRecords: [FavoriteRecord]
    @Query(sort: \SetListRecord.createdAt) private var setLists: [SetListRecord]
    @Query private var linkRecords: [SongLinkRecord]
    @StateObject private var metronome = Metronome()
    @StateObject private var scroller = AutoScroller()
    @AppStorage("fontSize") private var fontSize: Double = 18
    @AppStorage("showChords") private var showChords = true
    @AppStorage("fingerDraws") private var fingerDraws = UIDevice.current.userInterfaceIdiom == .phone
    /// Letra en una o dos columnas (para todas las canciones).
    @AppStorage("columns") private var columns = 1

    @State private var mode: NotebookMode = .read
    @State private var editingLine: LineAnchor?
    @State private var tool: DrawingTool = .pen(.black)
    @State private var canvasGeneration = 0
    @State private var pinchBase: Double?
    @State private var zoomHUD: Int?
    @State private var lineToEdit: LineAnchor?
    @State private var showTempo = false
    @State private var showEditor = false
    @State private var confirmDelete = false
    @State private var showLinks = false
    @State private var chordToShow: ChordRequest?
    @State private var newStanzaAt: StanzaSlot?
    @State private var showPDF = false

    static let baseFontSize = 18.0

    init(song: Song, queue: SongQueue? = nil, onOpen: @escaping (String) -> Void = { _ in },
         onClose: @escaping () -> Void = {}) {
        self.song = song
        self.queue = queue
        self.onOpen = onOpen
        self.onClose = onClose
        let id = song.id
        _records = Query(filter: #Predicate<SongSettingsRecord> { $0.songID == id })
        _annotationRecords = Query(filter: #Predicate<AnnotationRecord> { $0.songID == id })
        _drawingRecords = Query(filter: #Predicate<DrawingRecord> { $0.songID == id })
        _editRecords = Query(filter: #Predicate<SongEditRecord> { $0.songID == id })
        _favoriteRecords = Query(filter: #Predicate<FavoriteRecord> { $0.songID == id })
        _linkRecords = Query(filter: #Predicate<SongLinkRecord> { $0.songID == id }, sort: \.createdAt)
    }

    private var editRecord: SongEditRecord? { editRecords.first }
    private var isCustom: Bool { editRecord?.isCustom == true }
    private var isEditedOriginal: Bool { editRecord != nil && !isCustom }

    /// La lista desde la que se abrió la canción (si es una lista propia): el tono puede ser distinto ahí.
    private var activeList: SetListRecord? {
        guard let id = queue?.listID else { return nil }
        return setLists.first { $0.id == id }
    }
    private var listTranspose: Int? { activeList?.transpose(for: song.id) }

    /// Tono, cejilla y notación: los de la canción, con el tono de la lista si tiene uno.
    private var settings: ChordSettings {
        var s = records.first?.settings ?? ChordSettings()
        if let t = listTranspose { s.transpose = t }
        return s
    }
    private var presentation: SongPresentation { SongPresentation(song: song, settings: settings) }
    private var annotationsByLine: [LineAnchor: [AnnotationRecord]] {
        Dictionary(grouping: annotationRecords, by: \.anchor)
    }

    var body: some View {
        let blocks = presentation.blocks
        let byLine = annotationsByLine
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if columns == 2 && blocks.count > 1 {
                    let split = Self.columnSplit(blocks)
                    HStack(alignment: .top, spacing: 40) {
                        column(blocks, 0..<split, byLine)
                        column(blocks, split..<blocks.count, byLine)
                    }
                } else {
                    column(blocks, 0..<blocks.count, byLine)
                }
                if mode == .edit && blocks.isEmpty {
                    AddStanzaButton { newStanzaAt = StanzaSlot(index: 0) }
                }
            }
            .background(ScrollViewFinder { scroller.scrollView = $0 })
            // En modo Leer, tocar un acorde muestra cómo se toca.
            .environment(\.onTapChord, chordTapAction)
            .padding(.leading, 30)
            .padding(.trailing, 18)
            .padding(.top, 12)
            .padding(.bottom, (mode == .draw ? 150 : 90) + (metronome.isPlaying ? 50 : 0)
                     + (queue != nil && mode == .read ? 50 : 0) + (scroller.isActive ? 50 : 0))
            .frame(maxWidth: columns == 2 ? 1500 : 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollDisabled(mode == .draw && fingerDraws)
        .simultaneousGesture(zoomGesture, including: mode == .draw ? .subviews : .all)
        .background(NotebookPaper())
        .overlay(alignment: .bottom) {
            VStack(spacing: 10) {
                if mode == .draw {
                    DrawingPalette(tool: $tool, fingerDraws: $fingerDraws, onClearAll: clearDrawings)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if metronome.isPlaying && !showTempo {
                    MetronomePill(metronome: metronome, onTap: { showTempo = true })
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if scroller.isActive {
                    AutoScrollPill(scroller: scroller)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if let queue, mode == .read {
                    QueueBar(queue: queue, onOpen: onOpen)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                ModeBar(mode: $mode, columns: $columns, showChords: $showChords,
                        isScrolling: scroller.isActive, onAutoScroll: toggleAutoScroll)
            }
            .padding(.bottom, 10)
            .animation(.snappy, value: mode)
            .animation(.snappy, value: metronome.isPlaying)
            .animation(.snappy, value: scroller.isActive)
        }
        .overlay {
            if let zoomHUD {
                Text("\(zoomHUD)%")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .transition(.opacity)
            }
        }
        .navigationTitle(song.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(item: $editingLine) { anchor in
            AnnotationSheet(
                lineText: lineText(anchor, in: blocks),
                existing: (byLine[anchor] ?? []).sorted { $0.createdAt < $1.createdAt },
                onDelete: delete,
                onDeleteAll: {
                    for r in byLine[anchor] ?? [] { context.delete(r) }
                    try? context.save()
                },
                onVoice: { setVoice($0, $1, at: anchor) },
                onInstrument: { add(.instrument, $0.id, detail: $1.rawValue, at: anchor) },
                onSticker: { add(.sticker, $0.id, at: anchor) },
                onNote: { add(.note, $0, at: anchor) },
                onMelody: { add(.melody, $0, at: anchor) }
            )
        }
        .sheet(item: $lineToEdit) { anchor in
            if let line = song.line(at: anchor) {
                LineEditSheet(line: line, suggestions: chordSuggestions, display: presentation.chord,
                              toOriginal: toOriginal,
                              onSave: { edited in save(song.replacingLine(at: anchor, with: edited)) },
                              onInsertBelow: { edited, new in
                                  let next = LineAnchor(block: anchor.block, line: anchor.line + 1)
                                  shiftMarks(.insertLine(after: anchor))
                                  save(song.replacingLine(at: anchor, with: edited).insertingLine(new, after: anchor))
                                  // Abre la línea nueva para ponerle acordes.
                                  if case .lyric = new {
                                      DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { lineToEdit = next }
                                  }
                              },
                              onDeleteLine: {
                                  shiftMarks(song.shiftForRemovingLine(at: anchor))
                                  save(song.removingLine(at: anchor))
                              })
            }
        }
        .sheet(item: $newStanzaAt) { slot in
            NewStanzaSheet { new in
                let mapped = new.map { SongBlock(label: $0.label, lines: $0.lines.map { $0.mappingChords(toOriginal) }) }
                shiftMarks(.insertBlocks(at: slot.index, count: mapped.count))
                save(song.insertingBlocks(mapped, at: slot.index))
            }
        }
        .sheet(isPresented: $showTempo) {
            TempoSheet(bpm: bpmBinding, signature: signatureBinding, arrangement: arrangementBinding,
                       metronome: metronome)
        }
        .sheet(item: $chordToShow) { request in
            ChordSheet(name: request.name,
                       definitions: presentation.shapeOffset == 0 ? song.chordDefinitions : [:],
                       capo: presentation.capo,
                       soundingAccidentals: presentation.soundingKey?.preferredAccidentals ?? .sharps)
        }
        .sheet(isPresented: $showLinks) {
            LinksSheet(songTitle: song.displayTitle, searchQuery: searchQuery, links: linkRecords,
                       onAdd: { url, title in
                           context.insert(SongLinkRecord(songID: song.id, url: url.absoluteString, title: title))
                           try? context.save()
                       },
                       onDelete: { record in
                           context.delete(record)
                           try? context.save()
                       })
        }
        .sheet(isPresented: $showEditor) {
            SongEditorSheet(heading: "Editar canción", title: song.displayTitle, blocks: song.blocks) { title, blocks in
                var edited = song
                edited.title = title
                edited.blocks = blocks
                save(edited)
            }
        }
        .confirmationDialog("¿Eliminar «\(song.displayTitle)»?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Eliminar canción", role: .destructive, action: deleteCustomSong)
        } message: {
            Text("Se borran también sus anotaciones y dibujos. No se puede deshacer.")
        }
        .sheet(isPresented: $showPDF) {
            PDFExportSheet(title: song.displayTitle,
                           songs: [PDFSong(presentation: presentation, bpm: records.first?.bpm,
                                           timeSignature: records.first?.bpm == nil ? nil
                                               : records.first?.timeSignature.description)])
        }
        .onAppear {
            syncMetronome()
            scroller.fontSize = fontSize
        }
        .onChange(of: fontSize) { scroller.fontSize = fontSize }
        .onChange(of: mode) { if mode != .read { scroller.pause() } }
        .onDisappear {
            metronome.stop()
            scroller.stop()
        }
    }

    // MARK: Acordes

    /// Solo en modo Leer: en Anotar y Editar el toque es para la línea.
    private var chordTapAction: ((String) -> Void)? {
        guard mode == .read && showChords else { return nil }
        return { name in chordToShow = ChordRequest(name: name) }
    }

    // MARK: Favoritas

    private var isFavorite: Bool { !favoriteRecords.isEmpty }

    private func toggleFavorite() {
        if favoriteRecords.isEmpty {
            context.insert(FavoriteRecord(songID: song.id))
        } else {
            for r in favoriteRecords { context.delete(r) }
        }
        try? context.save()
    }

    // MARK: Edición

    /// Acordes de la canción en el tono que se ve, sin repetir.
    private var chordSuggestions: [String] {
        var seen = Set<String>()
        return song.allChords.map(presentation.chord).filter { seen.insert($0).inserted }
    }

    /// Lo que el usuario escribe en el tono que ve se guarda en el tono original.
    private func toOriginal(_ chord: String) -> String {
        let p = presentation
        guard p.shapeOffset != 0 else { return chord }
        return Transposer.transpose(chord, by: -p.shapeOffset,
                                    accidentals: p.originalShapesKey?.preferredAccidentals ?? .sharps)
    }

    private func save(_ edited: Song) {
        if let editRecord {
            editRecord.song = edited
        } else {
            context.insert(SongEditRecord(song: edited, isCustom: false))
        }
        try? context.save()
    }

    private func restoreOriginal() {
        if let editRecord { context.delete(editRecord) }
        try? context.save()
    }

    /// Copia la canción (con sus ajustes, anotaciones y dibujos) a «Mis canciones».
    private func duplicate() {
        let customs = ((try? context.fetch(FetchDescriptor<SongEditRecord>())) ?? []).filter(\.isCustom)
        let number = max(SongEditRecord.firstCustomNumber - 1, customs.compactMap { $0.song?.number }.max() ?? 0) + 1
        let id = "mi-" + UUID().uuidString.prefix(8).lowercased()
        var copy = song.duplicated(id: id, number: number)
        copy.title = song.displayTitle + " (mi versión)"
        context.insert(SongEditRecord(song: copy, isCustom: true))
        for r in annotationRecords {
            if let kind = r.kind {
                context.insert(AnnotationRecord(songID: id, anchor: r.anchor, kind: kind, value: r.value, detail: r.detail))
            }
        }
        for d in drawingRecords {
            context.insert(DrawingRecord(songID: id, block: d.block, data: d.data))
        }
        for l in linkRecords {
            context.insert(SongLinkRecord(songID: id, url: l.url, title: l.title, createdAt: l.createdAt))
        }
        if let s = records.first {
            let r = SongSettingsRecord(songID: id)
            r.settings = s.settings
            r.bpm = s.bpm
            r.timeSignature = s.timeSignature
            r.arrangement = s.arrangement
            context.insert(r)
        }
        try? context.save()
        onOpen(id)
    }

    private func deleteCustomSong() {
        metronome.stop()
        for r in annotationRecords { context.delete(r) }
        for d in drawingRecords { context.delete(d) }
        for s in records { context.delete(s) }
        for f in favoriteRecords { context.delete(f) }
        for l in linkRecords { context.delete(l) }
        for list in setLists where list.songIDs.contains(song.id) {
            list.songIDs.removeAll { $0 == song.id }
        }
        if let editRecord { context.delete(editRecord) }
        try? context.save()
        onClose()
    }

    // MARK: Tempo

    private func settingsRecord() -> SongSettingsRecord {
        if let existing = records.first { return existing }
        let record = SongSettingsRecord(songID: song.id)
        context.insert(record)
        return record
    }

    private var bpmBinding: Binding<Int?> {
        Binding(get: { records.first?.bpm }, set: { value in
            settingsRecord().bpm = value
            try? context.save()
        })
    }

    private var signatureBinding: Binding<TimeSignature> {
        Binding(get: { records.first?.timeSignature ?? TimeSignature(beats: 4, unit: 4) }, set: { value in
            settingsRecord().timeSignature = value
            try? context.save()
        })
    }

    private var arrangementBinding: Binding<String> {
        Binding(get: { records.first?.arrangement ?? "" }, set: { value in
            settingsRecord().arrangement = value
            try? context.save()
        })
    }

    private func syncMetronome() {
        guard let record = records.first, let bpm = record.bpm else { return }
        metronome.configure(bpm: bpm, signature: record.timeSignature)
    }

    // MARK: Zoom

    /// Pellizcar con dos dedos agranda o achica la letra y los acordes (60 % a 240 %).
    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let base = pinchBase ?? fontSize
                pinchBase = base
                fontSize = min(max(base * Double(value.magnification), 11), 44)
                zoomHUD = Int((fontSize / Self.baseFontSize * 100).rounded())
            }
            .onEnded { _ in
                pinchBase = nil
                withAnimation(.easeOut.delay(0.6)) { zoomHUD = nil }
            }
    }

    // MARK: Anotaciones y dibujos

    private func lineText(_ anchor: LineAnchor, in blocks: [SongBlock]) -> String {
        guard blocks.indices.contains(anchor.block),
              blocks[anchor.block].lines.indices.contains(anchor.line) else { return "" }
        switch blocks[anchor.block].lines[anchor.line] {
        case let .lyric(text, _): return text
        case let .instrumental(_, _, text): return text
        case let .directive(text): return text
        }
    }

    private func add(_ kind: AnnotationKind, _ value: String, detail: String? = nil, at anchor: LineAnchor) {
        context.insert(AnnotationRecord(songID: song.id, anchor: anchor, kind: kind, value: value, detail: detail))
        try? context.save()
    }

    /// Pone una marca de voz. Si ya había una igual, la quita; si había otra del mismo estilo
    /// sobre las mismas palabras, la reemplaza.
    private func setVoice(_ voice: Voice, _ detail: VoiceMarkDetail, at anchor: LineAnchor) {
        let marks = annotationRecords.filter { $0.anchor == anchor && $0.kind == .voice }
        let same = marks.first { $0.value == voice.rawValue && VoiceMarkDetail($0.detail) == detail }
        for r in marks where VoiceMarkDetail(r.detail).overlaps(detail) {
            context.delete(r)
        }
        if same == nil {
            context.insert(AnnotationRecord(songID: song.id, anchor: anchor, kind: .voice, value: voice.rawValue,
                                            detail: detail.raw))
        }
        try? context.save()
    }

    /// Recorre anotaciones y dibujos cuando se insertan o quitan líneas o estrofas.
    private func shiftMarks(_ shift: AnchorShift) {
        guard shift != .none else { return }
        for r in annotationRecords {
            if let moved = shift.apply(to: r.anchor) {
                r.block = moved.block
                r.line = moved.line
            } else {
                context.delete(r)
            }
        }
        var drawingsMoved = false
        for d in drawingRecords {
            if let block = shift.apply(toBlock: d.block) {
                if block != d.block { d.block = block; drawingsMoved = true }
            } else {
                context.delete(d)
                drawingsMoved = true
            }
        }
        try? context.save()
        if drawingsMoved { canvasGeneration += 1 }
    }

    // MARK: Columnas

    /// Una columna de estrofas; en Editar, con botones para agregar estrofas.
    private func column(_ blocks: [SongBlock], _ range: Range<Int>,
                        _ byLine: [LineAnchor: [AnnotationRecord]]) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(Array(range), id: \.self) { index in
                BlockView(block: blocks[index], blockIndex: index, fontSize: fontSize, showChords: showChords,
                          annotations: byLine, isAnnotating: mode == .annotate, isEditing: mode == .edit,
                          onTapLine: { anchor in
                              if mode == .edit { lineToEdit = anchor } else { editingLine = anchor }
                          },
                          onDelete: delete)
                    .overlay {
                        // Sin acordes la letra se recorre: los dibujos quedarían fuera de lugar.
                        if showChords || mode == .draw {
                            BlockCanvas(initialData: drawingRecords.first { $0.block == index }?.data,
                                        isEditable: mode == .draw, tool: tool, fingerDraws: fingerDraws,
                                        onChange: { saveDrawing($0, block: index) })
                                .allowsHitTesting(mode == .draw)
                                .id("\(index)-\(canvasGeneration)")
                        }
                    }
                if mode == .edit {
                    AddStanzaButton { newStanzaAt = StanzaSlot(index: index + 1) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Dónde empieza la segunda columna: deja las dos con un alto parecido
    /// (la primera un poco más larga si no se puede exacto) sin partir estrofas.
    static func columnSplit(_ blocks: [SongBlock]) -> Int {
        let weights = blocks.map { $0.lines.count + 1 }
        let total = weights.reduce(0, +)
        var best = 1, bestDiff = Int.max, left = 0
        for k in 1..<blocks.count {
            left += weights[k - 1]
            let diff = abs(left - (total - left)) * 2 + (left < total - left ? 1 : 0)
            if diff < bestDiff { best = k; bestDiff = diff }
        }
        return best
    }

    private func delete(_ record: AnnotationRecord) {
        context.delete(record)
        try? context.save()
    }

    private func saveDrawing(_ data: Data, block: Int) {
        if let existing = drawingRecords.first(where: { $0.block == block }) {
            existing.data = data
        } else {
            context.insert(DrawingRecord(songID: song.id, block: block, data: data))
        }
        try? context.save()
    }

    private func clearDrawings() {
        for r in drawingRecords { context.delete(r) }
        try? context.save()
        canvasGeneration += 1
    }

    // MARK: Cabecera

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                Text(verbatim: String(song.number))
                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 4)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 46, height: 46)
                    .background(Theme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.album.uppercased())
                        .font(.caption2.weight(.bold))
                        .tracking(1.2)
                        .foregroundStyle(Theme.secondaryInk)
                    Text(song.displayTitle)
                        .font(.system(.title2, design: .serif).weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            FlowLayout {
                Group {
                    Menu {
                        songKeyMenu
                    } label: {
                        Chip(text: presentation.soundingKey.map { "Tono \($0.name(presentation.accidentals))" } ?? "Elegir tono",
                             systemImage: "music.note")
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Corrige el tono que se muestra, sin mover los acordes")
                    if let list = activeList, listTranspose != nil {
                        Chip(text: "Tono de «\(list.name)»", systemImage: "list.number", tint: .orange)
                    }
                    Chip(text: presentation.capo == 0 ? "Sin cejilla" : "Cejilla \(presentation.capo)",
                         systemImage: "guitars")
                    Button { showTempo = true } label: {
                        if let record = records.first, let bpm = record.bpm {
                            Chip(text: "♩ = \(bpm) · \(record.timeSignature)", systemImage: "metronome", tint: Theme.chord)
                        } else {
                            Chip(text: "Añadir tempo", systemImage: "metronome", tint: Theme.secondaryInk)
                        }
                    }
                    .buttonStyle(.plain)
                    ForEach(linkRecords.prefix(3)) { link in
                        Button { if let url = link.link { openURL(url) } } label: {
                            Chip(text: link.title, systemImage: link.kind.systemImage, tint: link.kind.tint)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button { showLinks = true } label: { Label("Editar links", systemImage: "pencil") }
                        }
                    }
                    Button { showLinks = true } label: {
                        if linkRecords.isEmpty {
                            Chip(text: "Añadir link", systemImage: "link", tint: Theme.secondaryInk)
                        } else {
                            Chip(text: linkRecords.count > 3 ? "+\(linkRecords.count - 3)" : "Links",
                                 systemImage: "link", tint: Theme.secondaryInk)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Links de la canción")
                    if isCustom {
                        Chip(text: "Mi canción", systemImage: "person.crop.circle", tint: .purple)
                    } else if isEditedOriginal {
                        Chip(text: "Editada", systemImage: "pencil", tint: .purple)
                    }
                    if settings.transpose != 0 {
                        Chip(text: settings.transpose > 0 ? "+\(settings.transpose) semitonos" : "\(settings.transpose) semitonos",
                             systemImage: "arrow.up.arrow.down", tint: .orange)
                    }
                }
                .padding(.trailing, 6)
                .padding(.bottom, 6)
            }
            let voices = Set(annotationRecords.filter { $0.kind == .voice }.compactMap { Voice(rawValue: $0.value) })
            if !voices.isEmpty {
                HStack(spacing: 14) {
                    ForEach(Voice.allCases.filter { voices.contains($0) }, id: \.self) { voice in
                        HStack(spacing: 5) {
                            Capsule().fill(Theme.voice(voice)).frame(width: 12, height: 4)
                            Text(voice.title)
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.voice(voice))
                    }
                }
            }
            if let arrangement = records.first?.arrangement, !arrangement.isEmpty {
                Button { showTempo = true } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "music.note.list")
                            .foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("ARREGLO")
                                .font(.caption2.weight(.bold))
                                .tracking(1)
                                .foregroundStyle(Theme.secondaryInk)
                            Text(arrangement)
                                .font(.subheadline)
                                .foregroundStyle(Theme.ink)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(Theme.paper, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
            if !song.chordDefinitions.isEmpty && showChords {
                Text(song.chordDefinitions.sorted { $0.key < $1.key }
                    .map { "\(presentation.chord($0.key))  \($0.value)" }.joined(separator: "     "))
                    .font(.caption.monospaced())
                    .foregroundStyle(Theme.secondaryInk)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.hairline))
        .shadow(color: .black.opacity(0.04), radius: 8, y: 3)
        .padding(.leading, -12)
    }

    // MARK: Barra de herramientas

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .secondaryAction) {
            Button(action: toggleFavorite) {
                Label(isFavorite ? "Quitar de favoritas" : "Añadir a favoritas",
                      systemImage: isFavorite ? "star.fill" : "star")
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { change { $0.transpose -= 1 } } label: {
                Label("Bajar medio tono", systemImage: "minus.circle")
            }
            Menu {
                keyMenu
            } label: {
                Text(presentation.soundingKey?.name(presentation.accidentals) ?? "Tono")
                    .font(.system(.headline, design: .rounded))
                    .foregroundStyle(Theme.chord)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Theme.chord.opacity(0.12), in: Capsule())
            }
            Button { change { $0.transpose += 1 } } label: {
                Label("Subir medio tono", systemImage: "plus.circle")
            }
            Menu {
                optionsMenu
            } label: {
                Label("Opciones", systemImage: "slider.horizontal.3")
            }
        }
    }

    @ViewBuilder
    private var keyMenu: some View {
        if let original = presentation.originalShapesKey?.transposed(by: presentation.originalCapo) {
            Section("Elegir tono") {
                ForEach(-6..<6) { shift in
                    let key = original.transposed(by: shift)
                    Button {
                        change { $0.transpose = shift }
                    } label: {
                        if shift == settings.transpose {
                            Label(keyLabel(key, shift), systemImage: "checkmark")
                        } else {
                            Text(keyLabel(key, shift))
                        }
                    }
                }
            }
        }
    }

    /// Corregir el «Tono» que se muestra cuando el primer acorde engaña. No cambia los acordes:
    /// guarda en la canción en qué tono están escritos.
    @ViewBuilder
    private var songKeyMenu: some View {
        Section("¿En qué tono suena? (no mueve los acordes)") {
            Menu("Mayores") {
                ForEach(Key.all.filter { !$0.isMinor }, id: \.self) { key in songKeyButton(key) }
            }
            Menu("Menores") {
                ForEach(Key.all.filter(\.isMinor), id: \.self) { key in songKeyButton(key) }
            }
            if song.key != nil {
                Button {
                    var edited = song
                    edited.key = nil
                    save(edited)
                } label: {
                    Label("Detectar con el primer acorde", systemImage: "wand.and.stars")
                }
            }
        }
    }

    private func songKeyButton(_ key: Key) -> some View {
        Button {
            var edited = song
            edited.key = presentation.writtenKey(forSounding: key).name()
            save(edited)
        } label: {
            if key == presentation.soundingKey {
                Label(key.name(), systemImage: "checkmark")
            } else {
                Text(key.name())
            }
        }
    }

    // MARK: Desplazamiento y búsqueda

    private func toggleAutoScroll() {
        if scroller.isActive {
            scroller.stop()
        } else {
            mode = .read
            scroller.fontSize = fontSize
            scroller.start()
        }
    }

    private var searchQuery: String { SongLinks.searchQuery(title: song.displayTitle, album: song.album) }

    private func keyLabel(_ key: Key, _ shift: Int) -> String {
        let name = key.name()
        switch shift {
        case 0: return "\(name) (original)"
        case let s where s > 0: return "\(name) (+\(s))"
        default: return "\(name) (\(shift))"
        }
    }

    @ViewBuilder
    private var optionsMenu: some View {
        Section("Canción") {
            Button { showTempo = true } label: {
                Label("Tempo, metrónomo y arreglo", systemImage: "metronome")
            }
            Button { showEditor = true } label: {
                Label("Editar letra y acordes", systemImage: "square.and.pencil")
            }
            Button(action: toggleFavorite) {
                Label(isFavorite ? "Quitar de favoritas" : "Añadir a favoritas",
                      systemImage: isFavorite ? "star.slash" : "star")
            }
            Menu {
                ForEach(setLists) { list in
                    Button {
                        list.songIDs.append(song.id)
                        try? context.save()
                    } label: {
                        if list.songIDs.contains(song.id) {
                            Label(list.name, systemImage: "checkmark")
                        } else {
                            Text(list.name)
                        }
                    }
                }
                Button {
                    context.insert(SetListRecord(name: "Lista \(setLists.count + 1)", songIDs: [song.id]))
                    try? context.save()
                } label: {
                    Label("Lista nueva", systemImage: "plus")
                }
            } label: {
                Label("Añadir a una lista", systemImage: "text.badge.plus")
            }
            Button(action: duplicate) {
                Label("Duplicar como mi versión", systemImage: "plus.square.on.square")
            }
            Button { showPDF = true } label: {
                Label("Exportar PDF", systemImage: "doc.richtext")
            }
            Menu {
                Button {
                    if let url = SongLinks.searchURL(.spotify, query: searchQuery) { openURL(url) }
                } label: {
                    Label("Spotify", systemImage: LinkKind.spotify.systemImage)
                }
                Button {
                    if let url = SongLinks.searchURL(.youtube, query: searchQuery) { openURL(url) }
                } label: {
                    Label("YouTube", systemImage: LinkKind.youtube.systemImage)
                }
            } label: {
                Label("Buscar la canción", systemImage: "magnifyingglass")
            }
            if isEditedOriginal {
                Button(role: .destructive, action: restoreOriginal) {
                    Label("Restaurar canción original", systemImage: "arrow.uturn.backward")
                }
            }
            if isCustom {
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label("Eliminar canción", systemImage: "trash")
                }
            }
        }
        Section("Cejilla") {
            Picker("Cejilla", selection: Binding(
                get: { presentation.capo },
                set: { capo in change { $0.capo = capo == presentation.originalCapo ? nil : capo } }
            )) {
                ForEach(0...9, id: \.self) { capo in
                    Text(capoLabel(capo)).tag(capo)
                }
            }
            if let suggested = presentation.suggestedCapo, suggested != presentation.capo {
                Button("Sugerir cejilla (\(capoLabel(suggested)))") {
                    change { $0.capo = suggested == presentation.originalCapo ? nil : suggested }
                }
            }
        }
        Section("Notación") {
            Picker("Notación", selection: Binding(
                get: { settings.accidentals },
                set: { acc in change { $0.accidentals = acc } }
            )) {
                Text("Automática").tag(Accidentals?.none)
                Text("Sostenidos (♯)").tag(Accidentals?.some(.sharps))
                Text("Bemoles (♭)").tag(Accidentals?.some(.flats))
            }
        }
        Section("Zoom (también con dos dedos)") {
            Button { fontSize = min(fontSize + 2, 44) } label: {
                Label("Acercar", systemImage: "plus.magnifyingglass")
            }
            Button { fontSize = max(fontSize - 2, 11) } label: {
                Label("Alejar", systemImage: "minus.magnifyingglass")
            }
            Button { fontSize = Self.baseFontSize } label: {
                Label("Tamaño normal", systemImage: "1.magnifyingglass")
            }
            Toggle("Mostrar acordes", isOn: $showChords)
            Toggle("Dos columnas", isOn: Binding(get: { columns == 2 }, set: { columns = $0 ? 2 : 1 }))
            Button(action: toggleAutoScroll) {
                Label(scroller.isActive ? "Quitar desplazamiento automático" : "Desplazamiento automático",
                      systemImage: "arrow.down.circle")
            }
        }
        if let list = activeList {
            Section("Lista «\(list.name)»: el tono se guarda solo en esta lista") {
                if listTranspose != nil {
                    Button {
                        list.setTranspose(nil, for: song.id)
                        try? context.save()
                    } label: {
                        Label("Usar el tono normal de la canción", systemImage: "arrow.uturn.backward")
                    }
                }
            }
        }
        if !settings.isDefault {
            Button("Volver al tono original", role: .destructive) {
                change { $0 = ChordSettings() }
            }
        }
    }

    private func capoLabel(_ capo: Int) -> String {
        let base = capo == 0 ? "Sin cejilla" : "Traste \(capo)"
        return capo == presentation.originalCapo ? "\(base) (original)" : base
    }

    /// Cambia los ajustes de esta canción y los guarda.
    /// Abierta desde una lista propia, el tono se guarda solo en esa lista; la cejilla y la notación, en la canción.
    private func change(_ update: (inout ChordSettings) -> Void) {
        let record: SongSettingsRecord
        if let existing = records.first {
            record = existing
        } else {
            record = SongSettingsRecord(songID: song.id)
            context.insert(record)
        }
        var s = settings
        update(&s)
        // Mantiene el tono entre -6 y +5 semitonos (una octava).
        s.transpose = ((s.transpose + 6) % 12 + 12) % 12 - 6
        if let list = activeList {
            let songTranspose = record.transpose
            list.setTranspose(s.transpose == songTranspose ? nil : s.transpose, for: song.id)
            s.transpose = songTranspose
        }
        record.settings = s
        try? context.save()
    }
}

/// Barra flotante para cambiar entre Leer, Anotar, Dibujar y Editar,
/// con accesos rápidos a una o dos columnas y al modo día/noche.
private struct ModeBar: View {
    @Binding var mode: NotebookMode
    @Binding var columns: Int
    @Binding var showChords: Bool
    let isScrolling: Bool
    let onAutoScroll: () -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        HStack(spacing: 4) {
            ForEach(NotebookMode.allCases) { m in
                Button {
                    mode = m
                } label: {
                    // Solo el modo activo muestra su nombre, para que quepan los cuatro.
                    HStack(spacing: 6) {
                        Image(systemName: m.symbol)
                        if mode == m { Text(m.title) }
                    }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, mode == m ? 16 : 13)
                        .padding(.vertical, 10)
                        .background(mode == m ? Theme.accent : .clear, in: Capsule())
                        .foregroundStyle(mode == m ? Color.white : Theme.ink)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(m.title)
                .accessibilityAddTraits(mode == m ? .isSelected : [])
            }
            Rectangle()
                .fill(Theme.hairline)
                .frame(width: 1, height: 22)
                .padding(.horizontal, 3)
            // En iPhone no caben todos: las dos columnas quedan en el menú de opciones.
            if sizeClass != .compact {
                Button {
                    withAnimation(.snappy) { columns = columns == 2 ? 1 : 2 }
                } label: {
                    Image(systemName: columns == 2 ? "rectangle.split.2x1.fill" : "rectangle.split.2x1")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 38, height: 38)
                        .foregroundStyle(columns == 2 ? Theme.accent : Theme.ink)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(columns == 2 ? "Ver en una columna" : "Ver en dos columnas")
            }
            Button {
                withAnimation(.snappy) { showChords.toggle() }
            } label: {
                Image(systemName: "music.mic")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 38, height: 38)
                    .background(showChords ? .clear : Theme.accent.opacity(0.15), in: Circle())
                    .foregroundStyle(showChords ? Theme.ink : Theme.accent)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showChords ? "Solo letra (ocultar acordes)" : "Mostrar acordes")
            .accessibilityAddTraits(showChords ? [] : .isSelected)
            Button(action: onAutoScroll) {
                Image(systemName: isScrolling ? "arrow.down.circle.fill" : "arrow.down.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 38, height: 38)
                    .foregroundStyle(isScrolling ? Theme.accent : Theme.ink)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isScrolling ? "Quitar desplazamiento automático" : "Desplazamiento automático")
            AppearanceToggle()
                .frame(width: 38, height: 38)
                .padding(.trailing, 2)
        }
        .animation(.snappy, value: mode)
        .padding(5)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
    }
}

/// Aviso flotante mientras suena el metrónomo: pulso, tempo y botón para parar.
private struct MetronomePill: View {
    @ObservedObject var metronome: Metronome
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            BeatDots(beats: metronome.signature.beats, current: metronome.beat,
                     signature: metronome.signature, size: 8)
            Button(action: onTap) {
                Text("\(metronome.bpm) BPM · \(metronome.signature.description)")
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.ink)
            }
            .buttonStyle(.plain)
            Button { metronome.stop() } label: {
                Image(systemName: "stop.fill")
                    .font(.footnote)
                    .frame(width: 28, height: 28)
                    .background(Color.red, in: Circle())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Parar metrónomo")
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline))
        .shadow(color: .black.opacity(0.10), radius: 10, y: 3)
    }
}

extension Song {
    /// Los títulos del cancionero vienen en mayúsculas; los del usuario se dejan como están.
    var displayTitle: String {
        title == title.uppercased() ? title.capitalized(with: Locale(identifier: "es")) : title
    }
}

/// Anterior y siguiente dentro de la lista desde la que se abrió la canción.
private struct QueueBar: View {
    let queue: SongQueue
    let onOpen: (String) -> Void

    var body: some View {
        HStack(spacing: 0) {
            step(queue.previous, systemImage: "chevron.left", label: "Anterior")
            VStack(spacing: 0) {
                Text(queue.name)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Theme.secondaryInk)
                    .lineLimit(1)
                Text("\(queue.index + 1) de \(queue.count)")
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.ink)
            }
            .frame(minWidth: 90)
            step(queue.next, systemImage: "chevron.right", label: "Siguiente")
        }
        .padding(4)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.hairline))
        .shadow(color: .black.opacity(0.10), radius: 10, y: 3)
    }

    private func step(_ song: Song?, systemImage: String, label: String) -> some View {
        Button {
            if let song { onOpen(song.id) }
        } label: {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.bold))
                .frame(width: 40, height: 36)
                .foregroundStyle(song == nil ? Theme.hairline : Theme.accent)
        }
        .buttonStyle(.plain)
        .disabled(song == nil)
        .accessibilityLabel(song.map { "\(label): \($0.displayTitle)" } ?? label)
    }
}
