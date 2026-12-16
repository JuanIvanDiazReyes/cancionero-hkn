import CancioneroCore
import SwiftData
import SwiftUI
import UIKit

/// Una canción lista para el PDF: con el tono, la cejilla y el tempo que tiene en la app.
struct PDFSong: Sendable {
    let presentation: SongPresentation
    var bpm: Int?
    var timeSignature: String?

    /// Las canciones con los ajustes guardados en la app (y el tono de la lista, si se exporta una lista).
    @MainActor
    static func make(_ songs: [Song], context: ModelContext, list: SetListRecord? = nil) -> [PDFSong] {
        let records = (try? context.fetch(FetchDescriptor<SongSettingsRecord>())) ?? []
        let byID = Dictionary(records.map { ($0.songID, $0) }, uniquingKeysWith: { a, _ in a })
        return songs.map { song in
            let record = byID[song.id]
            var settings = record?.settings ?? ChordSettings()
            if let t = list?.transpose(for: song.id) { settings.transpose = t }
            return PDFSong(presentation: SongPresentation(song: song, settings: settings),
                           bpm: record?.bpm, timeSignature: record?.bpm == nil ? nil : record?.timeSignature.description)
        }
    }
}

struct PDFOptions: Sendable {
    var title: String
    var subtitle: String?
    var columns = 1
    var includeChords = true
    var newPagePerSong = false
    var includeIndex = true
}

/// Arma el PDF (tamaño carta) a mano con UIKit: acordes sobre la sílaba, estrofas sin partir
/// cuando caben en la columna, índice con número de página y número de página abajo.
enum SongbookPDF {
    static let pageSize = CGSize(width: 612, height: 792)

    static func render(_ songs: [PDFSong], options: PDFOptions, chordColor: UIColor) -> Data {
        Composer(options: options, chordColor: chordColor).render(songs)
    }

    /// Escribe el PDF en una carpeta temporal para compartirlo, imprimirlo o guardarlo en Archivos.
    static func temporaryURL(_ data: Data, named name: String) throws -> URL {
        let safe = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        let folder = FileManager.default.temporaryDirectory.appending(path: "pdf", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(safe).pdf")
        try data.write(to: url, options: .atomic)
        return url
    }
}

private final class Composer {
    struct Unit {
        var height: CGFloat
        var draw: (CGPoint) -> Void
    }

    struct Group {
        var units: [Unit]
        var spaceBefore: CGFloat
        var song: Int?
        var newPage = false
        var height: CGFloat { units.reduce(0) { $0 + $1.height } }
    }

    struct Placement {
        let page: Int
        let origin: CGPoint
        let unit: Unit
    }

    let options: PDFOptions
    let margin = UIEdgeInsets(top: 48, left: 46, bottom: 56, right: 46)
    let gap: CGFloat = 26
    let columnWidth: CGFloat

    let lyricFont: UIFont
    let chordFont: UIFont
    let titleFont: UIFont
    let numberFont: UIFont
    let metaFont: UIFont
    let labelFont: UIFont
    let directiveFont: UIFont
    let headingFont: UIFont
    let indexFont: UIFont

    let ink = UIColor(red: 0.11, green: 0.11, blue: 0.10, alpha: 1)
    let gray = UIColor(red: 0.42, green: 0.40, blue: 0.36, alpha: 1)
    let hairline = UIColor(red: 0.85, green: 0.82, blue: 0.76, alpha: 1)
    let chordColor: UIColor

    init(options: PDFOptions, chordColor: UIColor) {
        self.options = options
        self.chordColor = chordColor
        let cols = CGFloat(max(options.columns, 1))
        columnWidth = (SongbookPDF.pageSize.width - margin.left - margin.right - gap * (cols - 1)) / cols
        let base: CGFloat = options.columns == 2 ? 10 : 12
        lyricFont = Self.font(base, design: .serif)
        chordFont = Self.font(base * 0.9, weight: .bold, design: .rounded)
        titleFont = Self.font(base * 1.45, weight: .bold, design: .serif)
        numberFont = Self.font(base * 1.0, weight: .bold, design: .rounded)
        metaFont = Self.font(base * 0.78, weight: .medium)
        labelFont = Self.font(base * 0.72, weight: .bold, design: .rounded)
        directiveFont = Self.font(base * 0.92, design: .serif, italic: true)
        headingFont = Self.font(24, weight: .bold, design: .serif)
        indexFont = Self.font(options.columns == 2 ? 9.5 : 11, design: .serif)
    }

    static func font(_ size: CGFloat, weight: UIFont.Weight = .regular,
                     design: UIFontDescriptor.SystemDesign = .default, italic: Bool = false) -> UIFont {
        var d = UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor
        if let x = d.withDesign(design) { d = x }
        if italic, let x = d.withSymbolicTraits(d.symbolicTraits.union(.traitItalic)) { d = x }
        return UIFont(descriptor: d, size: size)
    }

    // MARK: Página

    var bottom: CGFloat { SongbookPDF.pageSize.height - margin.bottom }
    var headingHeight: CGFloat { options.subtitle == nil ? 46 : 62 }
    var showsIndex = false
    var indexPages = 0
    var indexRowHeight: CGFloat { ceil(indexFont.lineHeight * 1.45) }

    /// Dónde empieza el contenido: la primera página lleva el título del documento.
    func top(_ page: Int) -> CGFloat {
        margin.top + (page == 0 ? headingHeight : 0) + (page == 0 && showsIndex ? 30 : 0)
    }

    func columnX(_ column: Int) -> CGFloat {
        margin.left + CGFloat(column) * (columnWidth + gap)
    }

    // MARK: Armar

    func render(_ songs: [PDFSong]) -> Data {
        showsIndex = options.includeIndex && songs.count > 1
        indexPages = showsIndex ? countIndexPages(songs.count) : 0

        var groups: [Group] = []
        for (i, song) in songs.enumerated() {
            groups += self.groups(for: song, index: i)
        }
        var songPages = [Int](repeating: 0, count: songs.count)
        let placements = paginate(groups, firstPage: indexPages, songPages: &songPages)
        let lastPage = max(placements.map(\.page).max() ?? 0, indexPages - 1, 0)
        let byPage = Dictionary(grouping: placements, by: \.page)

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: options.title, kCGPDFContextCreator as String: "CTEA"]
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: SongbookPDF.pageSize), format: format)
        return renderer.pdfData { ctx in
            for page in 0...lastPage {
                ctx.beginPage()
                if page == 0 { self.drawHeading() }
                if page < self.indexPages { self.drawIndex(page: page, songs: songs, songPages: songPages) }
                for p in byPage[page] ?? [] { p.unit.draw(p.origin) }
                self.drawFooter(page)
            }
        }
    }

    func paginate(_ groups: [Group], firstPage: Int, songPages: inout [Int]) -> [Placement] {
        var placements: [Placement] = []
        var page = firstPage, column = 0
        var y = top(page)
        let columns = max(options.columns, 1)
        func advance() {
            column += 1
            if column >= columns { column = 0; page += 1 }
            y = top(page)
        }
        func newPage() {
            column = 0
            page += 1
            y = top(page)
        }
        for group in groups {
            let atTop = y == top(page)
            if group.newPage && !(atTop && column == 0) { newPage() }
            var space = y == top(page) ? 0 : group.spaceBefore
            let columnHeight = bottom - top(page)
            if y + space + group.height > bottom && group.height <= columnHeight && y > top(page) {
                advance()
                space = 0
            }
            y += space
            if let song = group.song { songPages[song] = page }
            for unit in group.units {
                if y + unit.height > bottom && y > top(page) { advance() }
                placements.append(Placement(page: page, origin: CGPoint(x: columnX(column), y: y), unit: unit))
                y += unit.height
            }
        }
        return placements
    }

    /// Una canción en grupos que no se parten: título + primera estrofa, y luego cada estrofa.
    func groups(for song: PDFSong, index: Int) -> [Group] {
        let p = song.presentation
        var result: [Group] = []
        var header = [titleUnit(song)]
        let blocks = p.blocks.map { units(for: $0) }.filter { !$0.isEmpty }
        if let first = blocks.first { header += first }
        result.append(Group(units: header, spaceBefore: lyricFont.lineHeight * 2.2, song: index,
                            newPage: options.newPagePerSong))
        for block in blocks.dropFirst() {
            result.append(Group(units: block, spaceBefore: lyricFont.lineHeight * 0.9))
        }
        return result
    }

    func units(for block: SongBlock) -> [Unit] {
        block.lines.compactMap { line -> [Unit]? in
            switch line {
            case let .lyric(text, chords):
                return lyricUnits(text: text, chords: options.includeChords ? chords : [])
            case let .instrumental(label, chords, text):
                guard options.includeChords else { return nil }
                let s = NSMutableAttributedString()
                if let label {
                    s.append(NSAttributedString(string: label.uppercased() + "   ",
                                                attributes: [.font: labelFont, .foregroundColor: gray, .kern: 0.8]))
                    s.append(NSAttributedString(string: chords.joined(separator: "   "),
                                                attributes: [.font: chordFont, .foregroundColor: chordColor]))
                } else {
                    s.append(NSAttributedString(string: chords.isEmpty ? text : chords.joined(separator: "   "),
                                                attributes: [.font: chordFont, .foregroundColor: chordColor]))
                }
                return [textUnit(s, after: 3)]
            case let .directive(text):
                return [textUnit(NSAttributedString(string: text, attributes: [.font: directiveFont,
                                                                               .foregroundColor: gray]), after: 2)]
            }
        }.flatMap { $0 }
    }

    // MARK: Piezas

    func width(_ s: String, _ font: UIFont) -> CGFloat {
        ceil((s as NSString).size(withAttributes: [.font: font]).width)
    }

    func textUnit(_ s: NSAttributedString, after: CGFloat = 0) -> Unit {
        let w = columnWidth
        let rect = s.boundingRect(with: CGSize(width: w, height: .greatestFiniteMagnitude),
                                  options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        return Unit(height: ceil(rect.height) + after) { origin in
            s.draw(with: CGRect(x: origin.x, y: origin.y, width: w, height: ceil(rect.height) + 1),
                   options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        }
    }

    struct Piece {
        var x: CGFloat
        var chord: String?
        var text: String
    }

    /// Letra con los acordes encima de su sílaba; si no cabe, salta de renglón entre palabras.
    func lyricUnits(text: String, chords: [PositionedChord]) -> [Unit] {
        let chordGap = width(" ", chordFont)
        var rows: [[Piece]] = [[]]
        var x: CGFloat = 0
        for word in ChordLayout.words(text: text, chords: chords) {
            var pieces: [(chord: String?, text: String, width: CGFloat)] = []
            var wordWidth: CGFloat = 0
            for piece in word.pieces {
                let tw = width(piece.text, lyricFont)
                let cw = piece.chord.map { width($0, chordFont) + chordGap } ?? 0
                let w = max(tw, cw)
                pieces.append((piece.chord, piece.text, w))
                wordWidth += w
            }
            if x > 0 && x + wordWidth > columnWidth {
                rows.append([])
                x = 0
            }
            for piece in pieces {
                rows[rows.count - 1].append(Piece(x: x, chord: piece.chord, text: piece.text))
                x += piece.width
            }
        }
        let lyricFont = self.lyricFont, chordFont = self.chordFont, ink = self.ink, chordColor = self.chordColor
        let chordHeight = ceil(chordFont.lineHeight)
        let lyricHeight = ceil(lyricFont.lineHeight * 1.08)
        return rows.filter { !$0.isEmpty }.map { row in
            let hasChord = row.contains { $0.chord != nil }
            let lyricY = hasChord ? chordHeight : 0
            return Unit(height: lyricY + lyricHeight + 1) { origin in
                for piece in row {
                    if let chord = piece.chord {
                        (chord as NSString).draw(at: CGPoint(x: origin.x + piece.x, y: origin.y),
                                                 withAttributes: [.font: chordFont, .foregroundColor: chordColor])
                    }
                    (piece.text as NSString).draw(at: CGPoint(x: origin.x + piece.x, y: origin.y + lyricY),
                                                  withAttributes: [.font: lyricFont, .foregroundColor: ink])
                }
            }
        }
    }

    func titleUnit(_ song: PDFSong) -> Unit {
        let p = song.presentation
        let s = NSMutableAttributedString()
        s.append(NSAttributedString(string: "\(p.song.number)  ",
                                    attributes: [.font: numberFont, .foregroundColor: chordColor]))
        s.append(NSAttributedString(string: p.song.displayTitle,
                                    attributes: [.font: titleFont, .foregroundColor: ink]))
        var meta: [String] = []
        if !p.song.album.isEmpty { meta.append(p.song.album.capitalized(with: Locale(identifier: "es"))) }
        if options.includeChords {
            if let key = p.soundingKey { meta.append("Tono \(key.name(p.accidentals))") }
            if p.capo > 0 { meta.append("Cejilla \(p.capo)") }
        }
        if let bpm = song.bpm { meta.append("♩ = \(bpm)" + (song.timeSignature.map { " · \($0)" } ?? "")) }
        s.append(NSAttributedString(string: "\n" + meta.joined(separator: "  ·  "),
                                    attributes: [.font: metaFont, .foregroundColor: gray]))
        let title = textUnit(s, after: 6)
        let w = columnWidth
        let hairline = self.hairline
        // Línea fina bajo el título.
        return Unit(height: title.height + 8) { origin in
            title.draw(origin)
            let path = UIBezierPath()
            path.move(to: CGPoint(x: origin.x, y: origin.y + title.height + 1))
            path.addLine(to: CGPoint(x: origin.x + w, y: origin.y + title.height + 1))
            hairline.setStroke()
            path.lineWidth = 0.6
            path.stroke()
        }
    }

    // MARK: Encabezado, índice y pie

    func drawHeading() {
        let width = SongbookPDF.pageSize.width - margin.left - margin.right
        (options.title as NSString).draw(
            with: CGRect(x: margin.left, y: margin.top - 6, width: width, height: 34),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: [.font: headingFont, .foregroundColor: ink], context: nil)
        if let subtitle = options.subtitle {
            (subtitle as NSString).draw(at: CGPoint(x: margin.left, y: margin.top + 30),
                                        withAttributes: [.font: metaFont, .foregroundColor: gray])
        }
    }

    func countIndexPages(_ count: Int) -> Int {
        let columns = max(options.columns, 1)
        var remaining = count
        var pages = 0
        while remaining > 0 {
            let rows = Int((bottom - indexTop(pages)) / indexRowHeight)
            remaining -= max(rows, 1) * columns
            pages += 1
        }
        return pages
    }

    func indexTop(_ page: Int) -> CGFloat {
        page == 0 ? margin.top + headingHeight + 30 : margin.top
    }

    func drawIndex(page: Int, songs: [PDFSong], songPages: [Int]) {
        let columns = max(options.columns, 1)
        if page == 0 {
            ("ÍNDICE" as NSString).draw(at: CGPoint(x: margin.left, y: margin.top + headingHeight),
                                        withAttributes: [.font: labelFont, .foregroundColor: gray, .kern: 1.2])
        }
        // Cuántas entradas caben antes de esta página.
        var start = 0
        for p in 0..<page {
            start += Int((bottom - indexTop(p)) / indexRowHeight) * columns
        }
        let rows = Int((bottom - indexTop(page)) / indexRowHeight)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        for slot in 0..<(rows * columns) {
            let i = start + slot
            guard i < songs.count else { break }
            let column = slot / rows
            let row = slot % rows
            let x = columnX(column)
            let y = indexTop(page) + CGFloat(row) * indexRowHeight
            let pageText = "\(songPages[i] + 1)"
            let pageWidth = width(pageText, indexFont)
            let song = songs[i].presentation.song
            let title = "\(song.number)   \(song.displayTitle)"
            (title as NSString).draw(
                with: CGRect(x: x, y: y, width: columnWidth - pageWidth - 12, height: indexRowHeight),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                attributes: [.font: indexFont, .foregroundColor: ink, .paragraphStyle: paragraph], context: nil)
            (pageText as NSString).draw(at: CGPoint(x: x + columnWidth - pageWidth, y: y),
                                        withAttributes: [.font: indexFont, .foregroundColor: gray])
        }
    }

    func drawFooter(_ page: Int) {
        let y = SongbookPDF.pageSize.height - margin.bottom + 22
        let number = "\(page + 1)"
        let w = width(number, metaFont)
        (number as NSString).draw(at: CGPoint(x: (SongbookPDF.pageSize.width - w) / 2, y: y),
                                  withAttributes: [.font: metaFont, .foregroundColor: gray])
        if page > 0 {
            (options.title as NSString).draw(at: CGPoint(x: margin.left, y: y),
                                             withAttributes: [.font: metaFont, .foregroundColor: hairline])
        }
    }
}

// MARK: Hoja de opciones

/// Opciones del PDF (columnas, acordes, página por canción, índice) y botón para crearlo y compartirlo.
struct PDFExportSheet: View {
    let title: String
    let songs: [PDFSong]

    @Environment(\.dismiss) private var dismiss
    @AppStorage("pdfColumns") private var columns = 1
    @AppStorage("pdfChords") private var includeChords = true
    @State private var newPagePerSong: Bool
    @State private var includeIndex = true
    @State private var working = false
    @State private var sharing: SharedFile?
    @State private var errorMessage: String?

    init(title: String, songs: [PDFSong]) {
        self.title = title
        self.songs = songs
        _newPagePerSong = State(initialValue: songs.count > 1 && songs.count <= 30)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Contenido", value: songs.count == 1 ? "1 canción" : "\(songs.count) canciones")
                    Picker("Columnas", selection: $columns) {
                        Text("Una columna").tag(1)
                        Text("Dos columnas").tag(2)
                    }
                    .pickerStyle(.segmented)
                    Toggle("Incluir acordes", isOn: $includeChords)
                    if songs.count > 1 {
                        Toggle("Cada canción en una página nueva", isOn: $newPagePerSong)
                        Toggle("Índice al principio", isOn: $includeIndex)
                    }
                } footer: {
                    Text("Tamaño carta. Los acordes salen en el tono y con la cejilla que tienes en la app. Las anotaciones, marcas de voz y dibujos no se incluyen.")
                }
                Section {
                    Button(action: create) {
                        HStack {
                            Spacer()
                            if working {
                                ProgressView()
                                Text("Creando PDF…").padding(.leading, 8)
                            } else {
                                Label("Crear PDF", systemImage: "doc.richtext")
                                    .font(.headline)
                            }
                            Spacer()
                        }
                    }
                    .disabled(working || songs.isEmpty)
                }
            }
            .navigationTitle("Exportar PDF")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .sheet(item: $sharing) { file in
                ActivityView(url: file.url)
                    .presentationDetents([.medium, .large])
                    .ignoresSafeArea()
            }
            .alert(errorMessage ?? "", isPresented: Binding(get: { errorMessage != nil },
                                                             set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private func create() {
        working = true
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_MX")
        f.dateStyle = .long
        let options = PDFOptions(title: title, subtitle: songs.count > 1 ? f.string(from: .now) : nil,
                                 columns: columns, includeChords: includeChords,
                                 newPagePerSong: newPagePerSong, includeIndex: includeIndex)
        let color = UIColor(Theme.chord).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let songs = songs
        let name = title
        Task.detached(priority: .userInitiated) {
            let data = SongbookPDF.render(songs, options: options, chordColor: color)
            let result = Result { try SongbookPDF.temporaryURL(data, named: name) }
            await MainActor.run {
                working = false
                switch result {
                case let .success(url): sharing = SharedFile(url: url)
                case let .failure(error): errorMessage = "No se pudo crear el PDF: \(error.localizedDescription)"
                }
            }
        }
    }
}
