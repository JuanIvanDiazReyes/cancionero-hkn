import XCTest
@testable import CancioneroCore

final class VoiceMarkDetailTests: XCTestCase {
    func testOldMarksAreStripes() {
        XCTAssertEqual(VoiceMarkDetail(nil), VoiceMarkDetail(style: .stripe))
        XCTAssertEqual(VoiceMarkDetail(""), VoiceMarkDetail(style: .stripe))
    }

    func testRoundTrip() {
        let d = VoiceMarkDetail(style: .highlight, words: 1...3)
        XCTAssertEqual(d.raw, "highlight:1-3")
        XCTAssertEqual(VoiceMarkDetail(d.raw), d)
        XCTAssertEqual(VoiceMarkDetail("underline").words, nil)
        XCTAssertEqual(VoiceMarkDetail("underline").style, .underline)
        // Las franjas siempre son de toda la línea.
        XCTAssertNil(VoiceMarkDetail(style: .stripe, words: 0...1).words)
    }

    func testCharacterRange() {
        let text = "Al estar  en la presencia"
        XCTAssertEqual(VoiceMarkDetail(style: .underline).characterRange(in: text), 0..<text.count)
        XCTAssertEqual(VoiceMarkDetail(style: .underline, words: 1...2).characterRange(in: text), 3..<12)
        XCTAssertEqual(VoiceMarkDetail(style: .highlight, words: 4...9).characterRange(in: text), 16..<25)
    }

    func testOverlaps() {
        let a = VoiceMarkDetail(style: .highlight, words: 0...1)
        XCTAssertTrue(a.overlaps(VoiceMarkDetail(style: .highlight, words: 1...2)))
        XCTAssertFalse(a.overlaps(VoiceMarkDetail(style: .highlight, words: 2...3)))
        XCTAssertFalse(a.overlaps(VoiceMarkDetail(style: .underline, words: 0...1)))
        XCTAssertTrue(a.overlaps(VoiceMarkDetail(style: .highlight)))
    }

    func testNewInstruments() {
        XCTAssertEqual(Instrument.find("cajon")?.art, .cajon)
        XCTAssertEqual(Instrument.find("shakers")?.art, .shakers)
        XCTAssertNotNil(Instrument.find("percussion"))
    }
}

final class LineInsertionTests: XCTestCase {
    let song = Song(id: "s", number: 1, title: "T", album: "A", blocks: [
        SongBlock(lines: [.lyric(text: "uno", chords: []), .lyric(text: "dos", chords: [])]),
        SongBlock(lines: [.directive(text: "(CORO)")]),
    ])

    func testInsertAndRemoveLines() {
        let inserted = song.insertingLine(.lyric(text: "nueva", chords: []), after: LineAnchor(block: 0, line: 0))
        XCTAssertEqual(inserted.blocks[0].lines.map(\.displayText), ["uno", "nueva", "dos"])
        let removed = inserted.removingLine(at: LineAnchor(block: 0, line: 2))
        XCTAssertEqual(removed.blocks[0].lines.map(\.displayText), ["uno", "nueva"])
        // La única línea de una estrofa se lleva la estrofa.
        XCTAssertEqual(song.shiftForRemovingLine(at: LineAnchor(block: 1, line: 0)), .removeBlock(1))
        XCTAssertEqual(song.removingLine(at: LineAnchor(block: 1, line: 0)).blocks.count, 1)
    }

    func testInsertBlocks() {
        let b = SongBlock(lines: [.lyric(text: "x", chords: [])])
        XCTAssertEqual(song.insertingBlocks([b], at: 1).blocks.count, 3)
        XCTAssertEqual(song.insertingBlocks([b], at: 1).blocks[1], b)
        XCTAssertEqual(song.insertingBlocks([b], at: 99).blocks.last, b)
    }

    func testAnchorShifts() {
        let a = LineAnchor(block: 1, line: 2)
        XCTAssertEqual(AnchorShift.insertLine(after: LineAnchor(block: 1, line: 1)).apply(to: a), LineAnchor(block: 1, line: 3))
        XCTAssertEqual(AnchorShift.insertLine(after: LineAnchor(block: 1, line: 2)).apply(to: a), a)
        XCTAssertEqual(AnchorShift.insertLine(after: LineAnchor(block: 0, line: 0)).apply(to: a), a)
        XCTAssertNil(AnchorShift.removeLine(a).apply(to: a))
        XCTAssertEqual(AnchorShift.removeLine(LineAnchor(block: 1, line: 0)).apply(to: a), LineAnchor(block: 1, line: 1))
        XCTAssertEqual(AnchorShift.insertBlocks(at: 1, count: 2).apply(to: a), LineAnchor(block: 3, line: 2))
        XCTAssertEqual(AnchorShift.insertBlocks(at: 2, count: 2).apply(to: a), a)
        XCTAssertNil(AnchorShift.removeBlock(1).apply(to: a))
        XCTAssertEqual(AnchorShift.removeBlock(0).apply(to: a), LineAnchor(block: 0, line: 2))
        XCTAssertEqual(AnchorShift.removeBlock(0).apply(toBlock: 2), 1)
        XCTAssertNil(AnchorShift.removeBlock(2).apply(toBlock: 2))
        XCTAssertEqual(AnchorShift.removeLine(a).apply(toBlock: 1), 1)
    }
}

final class ChordNameTests: XCTestCase {
    func testParse() {
        XCTAssertEqual(ChordName("F#m7/E"), ChordName(root: "F", accidental: "#", quality: "m7", bass: "E"))
        XCTAssertEqual(ChordName("Bb"), ChordName(root: "B", accidental: "b", quality: ""))
        XCTAssertEqual(ChordName("Cadd9")?.quality, "add9")
        XCTAssertEqual(ChordName("D/F#")?.bass, "F#")
        XCTAssertNil(ChordName("Hola"))
    }

    func testName() {
        XCTAssertEqual(ChordName(root: "G", accidental: "", quality: "sus4", bass: "B").name, "Gsus4/B")
        for s in ["C", "F#m", "Ebmaj7", "A7/C#", "Dsus2"] { XCTAssertEqual(ChordName(s)?.name, s) }
    }
}

final class MappingChordsTests: XCTestCase {
    func testMapping() {
        let up: (String) -> String = { Transposer.transpose($0, by: 2, accidentals: .sharps) }
        XCTAssertEqual(SongLine.lyric(text: "hola", chords: [PositionedChord(pos: 1, chord: "C")]).mappingChords(up),
                       .lyric(text: "hola", chords: [PositionedChord(pos: 1, chord: "D")]))
        XCTAssertEqual(SongText.line(from: "| INTRO: G C").mappingChords(up),
                       .instrumental(label: "INTRO", chords: ["A", "D"], text: "INTRO: A D"))
        XCTAssertEqual(SongLine.directive(text: "x").mappingChords(up), .directive(text: "x"))
    }
}
