import XCTest
@testable import CancioneroCore

final class PastedSongTests: XCTestCase {
    func testChordsAboveLyrics() {
        let text = """
        Al estar en la presencia

        Cejilla 2
        INTRO: A E D

        A               C#m
        Al estar en la presencia
            D        E
          de mi Señor
        (Coro x2)
        """
        let r = PastedSong.parse(text)
        XCTAssertEqual(r.title, "Al estar en la presencia")
        XCTAssertEqual(r.capo, 2)
        XCTAssertEqual(r.blocks.count, 2)
        XCTAssertEqual(r.blocks[0].label, "INTRO")
        XCTAssertEqual(r.blocks[0].lines, [.instrumental(label: "INTRO", chords: ["A", "E", "D"], text: "INTRO: A E D")])
        XCTAssertEqual(r.blocks[1].lines[0], .lyric(text: "Al estar en la presencia",
                                                     chords: [PositionedChord(pos: 0, chord: "A"),
                                                              PositionedChord(pos: 16, chord: "C#m")]))
        // La letra tiene sangría de 2: los acordes se corren igual.
        XCTAssertEqual(r.blocks[1].lines[1], .lyric(text: "de mi Señor",
                                                     chords: [PositionedChord(pos: 2, chord: "D"),
                                                              PositionedChord(pos: 11, chord: "E")]))
        XCTAssertEqual(r.blocks[1].lines[2], .directive(text: "(Coro x2)"))
    }

    func testInlineBracketsAndChordPro() {
        let text = """
        {title: Sublime Gracia}
        {key: G}
        {soc}
        [G]Sublime [G7]gracia del [C]Señor
        {eoc}
        """
        let r = PastedSong.parse(text)
        XCTAssertEqual(r.title, "Sublime Gracia")
        XCTAssertEqual(r.key, "G")
        XCTAssertEqual(r.blocks.count, 1)
        XCTAssertEqual(r.blocks[0].lines[0], .directive(text: "(Coro)"))
        XCTAssertEqual(r.blocks[0].lines[1], .lyric(text: "Sublime gracia del Señor",
                                                     chords: [PositionedChord(pos: 0, chord: "G"),
                                                              PositionedChord(pos: 8, chord: "G7"),
                                                              PositionedChord(pos: 19, chord: "C")]))
    }

    func testLatinChordsAndHeaders() {
        let text = """
        Estrofa 1:
        Do        Lam
        Te alabaré
        Coro
        Fa#m/Do# Sol7
        Tú eres
        """
        let r = PastedSong.parse(text)
        XCTAssertNil(r.title)
        XCTAssertEqual(r.blocks.count, 1)
        let lines = r.blocks[0].lines
        XCTAssertEqual(lines[0], .directive(text: "Estrofa 1"))
        XCTAssertEqual(lines[1], .lyric(text: "Te alabaré", chords: [PositionedChord(pos: 0, chord: "C"),
                                                                     PositionedChord(pos: 10, chord: "Am")]))
        XCTAssertEqual(lines[2], .directive(text: "Coro"))
        XCTAssertEqual(lines[3], .lyric(text: "Tú eres", chords: [PositionedChord(pos: 0, chord: "F#m/C#"),
                                                                  PositionedChord(pos: 7, chord: "G7")]))
    }

    func testLyricsAreNotMistakenForChords() {
        XCTAssertFalse(PastedSong.isChordLine("Coronado de espinas"))
        XCTAssertFalse(PastedSong.isChordLine("Mi Dios"))
        XCTAssertTrue(PastedSong.isChordLine("G  D/F#  Em  -  C  (x2)"))
        XCTAssertNil(PastedSong.labelLine("Solo tú eres santo"))
        XCTAssertEqual(PastedSong.latinToLetters("Fadd9"), "Fadd9")
        XCTAssertEqual(PastedSong.latinToLetters("Sibm"), "Bbm")
    }

    func testChordLineWithoutLyricsIsInstrumental() {
        let r = PastedSong.parse("G D Em C\n\nHola")
        XCTAssertEqual(r.blocks[0].lines, [.instrumental(label: nil, chords: ["G", "D", "Em", "C"], text: "G D Em C")])
        XCTAssertEqual(r.blocks[1].lines, [.lyric(text: "Hola", chords: [])])
    }

    func testTabsKeepColumns() {
        let r = PastedSong.parse("G\tD\nHola mundo cruel")
        XCTAssertEqual(r.blocks[0].lines[0], .lyric(text: "Hola mundo cruel",
                                                     chords: [PositionedChord(pos: 0, chord: "G"),
                                                              PositionedChord(pos: 8, chord: "D")]))
    }

    func testKeyParseAndWrittenKey() {
        XCTAssertEqual(Key.parse("F#m"), Key(tonic: 6, isMinor: true))
        XCTAssertEqual(Key.parse("Bb"), Key(tonic: 10, isMinor: false))
        XCTAssertNil(Key.parse("Hola"))
        XCTAssertNil(Key.parse("G7"))

        var song = Song(id: "x", number: 1, title: "X", album: "A", capo: 2,
                        blocks: [SongBlock(lines: [.lyric(text: "a", chords: [PositionedChord(pos: 0, chord: "Em")])])])
        // Adivinado por el primer acorde: Em + cejilla 2 + 1 semitono = Gm.
        var p = SongPresentation(song: song, settings: ChordSettings(transpose: 1))
        XCTAssertEqual(p.soundingKey, Key(tonic: 7, isMinor: true))
        // El usuario dice que suena en A: la tonalidad escrita es A - 2 - 1 = F#. Los acordes no cambian.
        song.key = p.writtenKey(forSounding: Key(tonic: 9, isMinor: false)).name()
        p = SongPresentation(song: song, settings: ChordSettings(transpose: 1))
        XCTAssertEqual(song.key, "F#")
        XCTAssertEqual(p.soundingKey, Key(tonic: 9, isMinor: false))
        XCTAssertEqual(p.chord("Em"), "Fm")
    }
}

final class SongSearchTests: XCTestCase {
    func testSearchURLs() {
        XCTAssertEqual(SongLinks.searchURL(.spotify, query: "Al estar en la presencia")?.absoluteString,
                       "https://open.spotify.com/search/Al%20estar%20en%20la%20presencia")
        XCTAssertEqual(SongLinks.searchURL(.youtube, query: "Sé tú")?.absoluteString,
                       "https://www.youtube.com/results?search_query=S%C3%A9%20t%C3%BA")
        XCTAssertNil(SongLinks.searchURL(.drive, query: "x"))
        XCTAssertEqual(SongLinks.searchQuery(title: "Hola", album: "MIS CANCIONES"), "Hola")
        XCTAssertEqual(SongLinks.searchQuery(title: "Hola", album: "EL ARTE DE VIVIR"), "Hola El Arte De Vivir")
    }
}
