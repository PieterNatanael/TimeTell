//
//  Worry.swift
//  TimeTalk
//
//  Created by Pieter Yoshua Natanael on 04/12/24.
//

import Foundation

/// Model representing a single note entry.
struct Worry: Identifiable, Codable {
    let id = UUID()
    let text: String
    var realized = false
    let timestamp = Date()

    var daysAgo: Int {
        Calendar.current.dateComponents([.day], from: timestamp, to: Date()).day ?? 0
    }
}
