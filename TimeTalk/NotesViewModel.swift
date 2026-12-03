//
//  NotesViewModel.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 04/12/24.
//

import Foundation

/// Manages note data: loading, saving, and mutations.
/// NotesView reads `notes` and calls mutating functions here.
class WorryViewModel: ObservableObject {
    @Published var notes: [Worry] = []

    private let defaults = UserDefaults.standard
    private let storageKey = "SavedWorries"

    init() {
        load()
    }

    // MARK: - Mutations

    func addNote(_ text: String) {
        notes.append(Worry(text: text))
        save()
    }

    func deleteNote(atOffsets offsets: IndexSet) {
        notes.remove(atOffsets: offsets)
        save()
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
