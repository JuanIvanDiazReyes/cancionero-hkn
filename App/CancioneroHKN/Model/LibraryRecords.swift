import CancioneroCore
import Foundation
import SwiftData

/// Una canción marcada como favorita.
@Model
final class FavoriteRecord {
    @Attribute(.unique) var songID: String
    var createdAt: Date

    init(songID: String) {
        self.songID = songID
        self.createdAt = .now
    }
}

/// Una lista de canciones en orden (p. ej. el repertorio de una misa o un ensayo).
@Model
final class SetListRecord {
    @Attribute(.unique) var id: UUID
    var name: String
    var songIDs: [String]
    var createdAt: Date
    /// Tono de cada canción solo dentro de esta lista (id → semitonos), en JSON.
    var transposeData: Data? = nil

    init(id: UUID = UUID(), name: String, songIDs: [String] = [], createdAt: Date = .now,
         transposes: [String: Int] = [:]) {
        self.id = id
        self.name = name
        self.songIDs = songIDs
        self.createdAt = createdAt
        self.transposes = transposes
    }

    /// Semitonos por canción en esta lista. Sin entrada = el tono normal de la canción.
    var transposes: [String: Int] {
        get { transposeData.flatMap { try? JSONDecoder().decode([String: Int].self, from: $0) } ?? [:] }
        set { transposeData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
    }

    func transpose(for songID: String) -> Int? { transposes[songID] }

    func setTranspose(_ value: Int?, for songID: String) {
        var all = transposes
        all[songID] = value
        transposes = all
    }

    /// Copia de la lista (mismas canciones y tonos) con otro nombre.
    func duplicate(named name: String) -> SetListRecord {
        SetListRecord(name: name, songIDs: songIDs, transposes: transposes)
    }

    var backup: Backup.SetList {
        .init(id: id, name: name, songIDs: songIDs, createdAt: createdAt,
              transposes: transposes.isEmpty ? nil : transposes)
    }
}
