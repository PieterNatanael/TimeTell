//
//  NotesViewModel.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 04/12/24.
//

import Foundation

/// Manages note data: loading, saving, and mutations.
/// NotesView reads `notes` and calls mutating functions here.
final class WorryViewModel: ObservableObject {

    /// A deleted note, kept for a few seconds so it can be undone.
    struct DeletedNote: Equatable {
        let note: Worry
        let index: Int
    }

    @Published private(set) var notes: [Worry] = []
    @Published private(set) var recentlyDeleted: DeletedNote?

    private let defaults: UserDefaults
    private let storageKey = "SavedWorries"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    // MARK: - Mutations

    /// Adds a note. Returns false (and adds nothing) if it is only spaces.
    @discardableResult
    func addNote(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        notes.append(Worry(text: trimmed))
        save()
        return true
    }

    func delete(_ note: Worry) {
        guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return }
        recentlyDeleted = DeletedNote(note: note, index: index)
        notes.remove(at: index)
        save()
    }

    func deleteNote(atOffsets offsets: IndexSet) {
        offsets.map { notes[$0] }.forEach(delete)
    }

    /// Puts the last deleted note back where it was.
    func undoDelete() {
        guard let deleted = recentlyDeleted else { return }
        notes.insert(deleted.note, at: min(deleted.index, notes.count))
        recentlyDeleted = nil
        save()
    }

    /// Forgets the deleted note once its Undo has timed out.
    func clearUndo(for id: UUID) {
        if recentlyDeleted?.note.id == id { recentlyDeleted = nil }
    }

    func toggleRealized(for note: Worry) {
        guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return }
        notes[index].realized.toggle()
        save()
    }

    // MARK: - Persistence

    private func save() {
        if let encoded = try? JSONEncoder().encode(notes) {
            defaults.set(encoded, forKey: storageKey)
        }
    }

    private func load() {
        guard let data = defaults.data(forKey: storageKey),
              let loaded = try? JSONDecoder().decode([Worry].self, from: data) else { return }
        notes = loaded
    }
}
