import Foundation

/// Notes grouped by the day they were made, newest first.
nonisolated struct DaySection: Identifiable, Equatable {
    /// Start of the day.
    let id: Date
    let title: String
    let notes: [Note]
}

enum DaySections {
    /// Groups notes that are already newest first, keeping their order.
    static func group(_ notes: [Note], now: Date, calendar: Calendar = .current) -> [DaySection] {
        var sections: [DaySection] = []
        var currentDay: Date?
        var bucket: [Note] = []
        for note in notes {
            let day = calendar.startOfDay(for: note.createdAt)
            if day != currentDay, let finished = currentDay {
                sections.append(DaySection(id: finished, title: title(for: finished, now: now, calendar: calendar), notes: bucket))
                bucket = []
            }
            currentDay = day
            bucket.append(note)
        }
        if let finished = currentDay {
            sections.append(DaySection(id: finished, title: title(for: finished, now: now, calendar: calendar), notes: bucket))
        }
        return sections
    }

    /// "Today", "Yesterday", a weekday within the last week, otherwise the date.
    static func title(for day: Date, now: Date, calendar: Calendar = .current) -> String {
        let today = calendar.startOfDay(for: now)
        let daysAgo = calendar.dateComponents([.day], from: calendar.startOfDay(for: day), to: today).day ?? 0
        switch daysAgo {
        case 0:
            return Strings.Notes.today
        case 1:
            return Strings.Notes.yesterday
        case 2...6:
            return day.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.wide))
        default:
            let sameYear = calendar.component(.year, from: day) == calendar.component(.year, from: now)
            let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.wide)
            return day.formatted(sameYear ? style : style.year())
        }
    }
}

/// Instant search over note text: every word typed must appear, ignoring case and accents.
nonisolated enum NoteSearch {
    static func matches(_ text: String, query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        return words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    static func filter(_ notes: [Note], query: String) -> [Note] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return notes }
        return notes.filter { matches($0.text, query: trimmed) }
    }
}

/// Why two notes are shown as related: "Linked by you", "Both mention Lisbon",
/// or "Similar wording".
enum RelationReason {
    static let maximumWords = 2

    static func text(for link: Link, sharedKeywords: [String], otherNoteText: String) -> String {
        if link.origin == .user || link.status == .confirmed {
            return Strings.Notes.linkedByYou
        }
        let words = sharedKeywords.prefix(maximumWords).map { surfaceForm(of: $0, in: otherNoteText) }
        guard !words.isEmpty else { return Strings.Notes.similarWording }
        return Strings.Notes.bothMention(words.formatted(.list(type: .and)))
    }

    /// The keyword as the note writes it ("lisbon" → "Lisbon"), when it can be found.
    static func surfaceForm(of keyword: String, in text: String) -> String {
        guard let range = text.range(of: keyword, options: [.caseInsensitive, .diacriticInsensitive]) else { return keyword }
        return String(text[range])
    }
}
