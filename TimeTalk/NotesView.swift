//
//  NotesView.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 04/12/24.
//

import SwiftUI
import AVFoundation

struct NotesView: View {
    // MARK: - State
    @StateObject private var viewModel = WorryViewModel()
    @State private var showDeleteConfirmation = false
    @State private var selectedNote: Worry?
    @State private var newNoteText = ""
    @State private var soundEffect: AVAudioPlayer?
    @AppStorage(AppTheme.storageKey) private var theme: AppTheme = .ocean

    // MARK: - Formatters
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        return formatter
    }()

    var body: some View {
        ZStack {
            theme.backgroundGradient
                .ignoresSafeArea()

            VStack {
                ScreenHeader(title: "Time Tell Notes", showsPremium: false)

                List {
                    ForEach(viewModel.notes) { note in
                        VStack(alignment: .leading) {
                            Text(note.text)
                            HStack {
                                Text("Added: \(note.timestamp, formatter: dateFormatter)")
                                Spacer()
                                Text("\(note.daysAgo) days ago")
                                Button(action: { viewModel.toggleRealized(for: note) }) {
                                    Image(systemName: note.realized ? "checkmark.circle.fill" : "circle")
                                        .font(.title2)
                                        .foregroundColor(note.realized ? theme.highlight : .primary)
                                }
                                .buttonStyle(BorderlessButtonStyle())

                                Button(action: {
                                    selectedNote = note
                                    showDeleteConfirmation = true
                                }) {
                                    Image(systemName: "trash")
                                        .font(.title3.bold())
                                        .foregroundColor(theme.highlight)
                                }
                                .buttonStyle(BorderlessButtonStyle())
                            }
                            .foregroundColor(note.realized ? theme.highlight : .primary)
                        }
                    }
                    .onDelete { offsets in
                        viewModel.deleteNote(atOffsets: offsets)
                    }
                }
                .listStyle(PlainListStyle())

                TextField("Enter your notes", text: $newNoteText)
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
                .padding()
            }
            .alert(isPresented: $showDeleteConfirmation) {
                Alert(
                    title: Text("Delete Notes"),
                    message: Text("Are you sure you want to delete this note?"),
                    primaryButton: .destructive(Text("Yes")) {
                        if let note = selectedNote {
                            viewModel.deleteNote(atOffsets: IndexSet(viewModel.notes.indices.filter { viewModel.notes[$0].id == note.id }))
                            playSoundEffect()
                        }
                        selectedNote = nil
                    },
                    secondaryButton: .cancel(Text("No")) {
                        selectedNote = nil
                    }
                )
            }
        }
    }

    // MARK: - Actions

    private func addNote() {
        guard !newNoteText.isEmpty else { return }
        viewModel.addNote(newNoteText)
        newNoteText = ""
        playSoundEffect()
        showMessage(title: "Thank You!", message: "Thank you for sharing your notes.")
    }

    private func playSoundEffect() {
        if let soundURL = Bundle.main.url(forResource: "flute", withExtension: "mp3") {
            do {
                soundEffect = try AVAudioPlayer(contentsOf: soundURL)
                soundEffect?.play()
            } catch {
                print("Error loading sound file: \(error.localizedDescription)")
            }
        }
    }

    private func showMessage(title: String, message: String) {
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            let alertController = UIAlertController(title: title, message: message, preferredStyle: .alert)
            alertController.addAction(UIAlertAction(title: "OK", style: .default))
            windowScene.windows.first?.rootViewController?.present(alertController, animated: true)
        }
    }
}

// MARK: - Preview

struct NotesView_Previews: PreviewProvider {
    static var previews: some View {
        NotesView()
    }
}
