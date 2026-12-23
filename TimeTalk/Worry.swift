//
//  Worry.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 04/12/24.
//
//  (Named "Worry" for historical reasons: notes are stored under
//  "SavedWorries", so the name stays to keep existing notes.)
//

import Foundation

/// Model representing a single note entry.
struct Worry: Identifiable, Codable, Equatable {
    let id: UUID
    var text: String
    var realized: Bool
    let timestamp: Date

    init(text: String, timestamp: Date = Date()) {
        self.id = UUID()
        self.text = text
        self.realized = false
        self.timestamp = timestamp
    }

    /// Earlier versions declared `id` and `timestamp` with default values,
    /// which Swift's automatic decoding skips: every launch gave each note a
    /// new id and today's date. They were always saved, so read them back.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id        = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        text      = try container.decode(String.self, forKey: .text)
        realized  = try container.decodeIfPresent(Bool.self, forKey: .realized) ?? false
        timestamp = try container.decodeIfPresent(Date.self, forKey: .timestamp) ?? Date()
    }

    /// Calendar days since the note was added (a note from last night is 1 day old this morning).
    func daysAgo(now: Date = Date(), calendar: Calendar = .current) -> Int {
        let from = calendar.startOfDay(for: timestamp)
        let to = calendar.startOfDay(for: now)
        return max(0, calendar.dateComponents([.day], from: from, to: to).day ?? 0)
    }

    /// "Today", "Yesterday", "3 days ago".
    func ageLabel(now: Date = Date(), calendar: Calendar = .current) -> String {
        switch daysAgo(now: now, calendar: calendar) {
        case 0:  return String(localized: "Today")
        case 1:  return String(localized: "Yesterday")
        case let days: return String(localized: "\(days) days ago")
        }
    }
}
