//
//  NotesView.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 04/12/24.
//

import SwiftUI
import UIKit

struct NotesView: View {
    // MARK: - State
    @StateObject private var viewModel = WorryViewModel()
    @State private var newNoteText = ""
    @FocusState private var fieldFocused: Bool
    @CurrentTheme private var theme

    // MARK: - Formatters
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        return formatter
    }()

    private var canSave: Bool {
        !newNoteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            VStack {
                ScreenHeader(title: "Time Tell Notes")

                List {
                    ForEach(viewModel.notes) { note in
                        row(for: note)
                    }
                    .onDelete { offsets in
                        withAnimation { viewModel.deleteNote(atOffsets: offsets) }
                    }
                }
                .listStyle(PlainListStyle())
                .scrollDismissesKeyboard(.immediately)

                if let deleted = viewModel.recentlyDeleted {
                    undoBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        // Undo is offered for a few seconds, then the note is gone.
                        .task(id: deleted.note.id) {
                            try? await Task.sleep(nanoseconds: 5_000_000_000)
                            withAnimation { viewModel.clearUndo(for: deleted.note.id) }
                        }
                }

                TextField("Enter your notes", text: $newNoteText)
                    .focused($fieldFocused)
                    .submitLabel(.done)
                    .onSubmit(addNote)
                    .padding()

                Button(action: addNote) {
                    Text("Save Notes")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(theme.highlight)
                        .foregroundColor(theme.onHighlight)
                        .font(.title3.bold())
                        .cornerRadius(10)
                        .padding()
                        .shadow(color: Color.black.opacity(0.5), radius: 5, x: 0, y: 2)
                }
                .disabled(!canSave)
                .opacity(canSave ? 1 : 0.6)
                .padding()
            }
        }
        .onDisappear {
            if let id = viewModel.recentlyDeleted?.note.id { viewModel.clearUndo(for: id) }
        }
    }

    // MARK: - Rows

    private func row(for note: Worry) -> some View {
        VStack(alignment: .leading) {
            Text(note.text)
            HStack {
                Text("Added: \(note.timestamp, formatter: dateFormatter)")
                Spacer()
                Text(note.ageLabel())
                Button(action: { viewModel.toggleRealized(for: note) }) {
                    Image(systemName: note.realized ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundColor(note.realized ? theme.highlight : .primary)
                }
                .buttonStyle(BorderlessButtonStyle())
                .accessibilityLabel("Done")
                .accessibilityValue(note.realized ? "Checked" : "Not checked")
                .accessibilityHint("Marks this note as done")

                Button(action: { withAnimation { viewModel.delete(note) } }) {
                    Image(systemName: "trash")
                        .font(.title3.bold())
                        .foregroundColor(theme.highlight)
                }
                .buttonStyle(BorderlessButtonStyle())
                .accessibilityLabel("Delete note")
            }
            .foregroundColor(note.realized ? theme.highlight : .primary)
        }
    }

    /// Shown after a delete, whether by the trash button or a swipe.
    private var undoBar: some View {
        HStack {
            Text("Note deleted")
                .foregroundColor(.white)
            Spacer()
            Button("Undo") {
                withAnimation { viewModel.undoDelete() }
            }
            .font(.body.bold())
            .foregroundColor(.white)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.black.opacity(0.75))
        .cornerRadius(12)
        .padding(.horizontal)
        .padding(.top, 8)
    }

    // MARK: - Actions

    private func addNote() {
        guard viewModel.addNote(newNoteText) else { return }
        newNoteText = ""
        fieldFocused = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - Preview

struct NotesView_Previews: PreviewProvider {
    static var previews: some View {
        NotesView()
            .environmentObject(SubscriptionManager())
    }
}
