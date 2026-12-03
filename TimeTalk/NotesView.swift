//
//  NotesView.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 04/12/24.
//
//  Notes as cards, newest first. Tap the circle when a note is done (it
//  moves to the Done section), tap the text to edit it, and delete with
//  the trash button or a swipe (with Undo).
//

import SwiftUI
import UIKit

struct NotesView: View {
    // MARK: - State
    @EnvironmentObject private var viewModel: WorryViewModel
    @State private var newNoteText = ""
    @State private var editingNote: Worry?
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

            VStack(spacing: 0) {
                ScreenHeader(title: "Time Tell Notes")

                if viewModel.notes.isEmpty {
                    emptyState
                } else {
                    noteList
                }

                if let deleted = viewModel.recentlyDeleted {
                    undoBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        // Undo is offered for a few seconds, then the note is gone.
                        .task(id: deleted.note.id) {
                            try? await Task.sleep(nanoseconds: 5_000_000_000)
                            withAnimation { viewModel.clearUndo(for: deleted.note.id) }
                        }
                }

                inputArea
            }
        }
        .sheet(item: $editingNote) { note in
            NoteEditor(note: note) { newText in
                withAnimation { _ = viewModel.updateText(of: note, to: newText) }
            }
        }
        .onDisappear {
            if let id = viewModel.recentlyDeleted?.note.id { viewModel.clearUndo(for: id) }
        }
    }

    // MARK: - List

    private var noteList: some View {
        List {
            ForEach(viewModel.openNotes) { note in
                card(for: note)
            }
            .onDelete { offsets in
                let notes = viewModel.openNotes
                withAnimation { offsets.map { notes[$0] }.forEach(viewModel.delete) }
            }

            if !viewModel.doneNotes.isEmpty {
                Text("Done · \(viewModel.doneNotes.count)")
                    .font(.subheadline.bold())
                    .foregroundColor(.white.opacity(0.85))
                    .padding(.top, viewModel.openNotes.isEmpty ? 0 : 12)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .accessibilityAddTraits(.isHeader)

                ForEach(viewModel.doneNotes) { note in
                    card(for: note)
                }
                .onDelete { offsets in
                    let notes = viewModel.doneNotes
                    withAnimation { offsets.map { notes[$0] }.forEach(viewModel.delete) }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
    }

    private func card(for note: Worry) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { viewModel.toggleRealized(for: note) }
            } label: {
                Image(systemName: note.realized ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundColor(note.realized ? theme.highlight : .secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Done")
            .accessibilityValue(note.realized ? "Checked" : "Not checked")
            .accessibilityHint("Marks this note as done")

            Button {
                editingNote = note
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(note.text)
                        .strikethrough(note.realized)
                        .foregroundColor(note.realized ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .multilineTextAlignment(.leading)
                    Text("\(note.ageLabel()) · \(dateFormatter.string(from: note.timestamp))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edits the note")

            Button {
                withAnimation { viewModel.delete(note) }
            } label: {
                Image(systemName: "trash")
                    .font(.body)
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Delete note")
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
        )
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "note.text")
                .font(.system(size: 44))
                .foregroundColor(.white.opacity(0.85))
            Text("No notes yet")
                .font(.title3.bold())
                .foregroundColor(.white)
            Text("Write a goal, idea or reminder below.\nTap the circle when it's done.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundColor(.white.opacity(0.8))
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Input

    private var inputArea: some View {
        VStack(spacing: 10) {
            TextField("New note", text: $newNoteText)
                .focused($fieldFocused)
                .submitLabel(.done)
                .onSubmit(addNote)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(UIColor.secondarySystemGroupedBackground))
                )

            Button(action: addNote) {
                Text("Save Note")
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(theme.highlight)
                    .foregroundColor(theme.onHighlight)
                    .cornerRadius(12)
                    .shadow(color: Color.black.opacity(0.25), radius: 4, x: 0, y: 2)
            }
            .disabled(!canSave)
            .opacity(canSave ? 1 : 0.6)
        }
        .padding(.horizontal)
        .padding(.top, 10)
        .padding(.bottom, 14)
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
        guard withAnimation(.easeInOut(duration: 0.25), { viewModel.addNote(newNoteText) }) else { return }
        newNoteText = ""
        fieldFocused = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - Editor

/// Sheet for changing a note's text.
private struct NoteEditor: View {
    let note: Worry
    let onSave: (String) -> Void

    @State private var text: String
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss
    @CurrentTheme private var theme

    init(note: Worry, onSave: @escaping (String) -> Void) {
        self.note = note
        self.onSave = onSave
        _text = State(initialValue: note.text)
    }

    private var canSave: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .focused($focused)
                .padding(.horizontal)
                .navigationTitle("Edit Note")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            onSave(text)
                            dismiss()
                        }
                        .disabled(!canSave)
                    }
                }
                .onAppear { focused = true }
        }
        .tint(theme.highlight)
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Preview

struct NotesView_Previews: PreviewProvider {
    static var previews: some View {
        NotesView()
            .environmentObject(SubscriptionManager())
            .environmentObject(WorryViewModel())
    }
}
