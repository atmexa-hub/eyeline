import Foundation

public struct ScriptVersion: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var scriptID: UUID
    public var title: String
    public var body: String
    public var savedAt: Date

    public init(id: UUID = UUID(), scriptID: UUID, title: String, body: String, savedAt: Date) {
        self.id = id
        self.scriptID = scriptID
        self.title = title
        self.body = body
        self.savedAt = savedAt
    }
}

public struct SessionRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var scriptID: UUID
    public var scriptTitle: String
    public var startedAt: Date
    public var endedAt: Date
    public var duration: TimeInterval
    public var progress: Double
    public var averagePace: Double

    public init(
        id: UUID = UUID(),
        scriptID: UUID,
        scriptTitle: String,
        startedAt: Date,
        endedAt: Date,
        duration: TimeInterval,
        progress: Double,
        averagePace: Double
    ) {
        self.id = id
        self.scriptID = scriptID
        self.scriptTitle = scriptTitle
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.duration = duration
        self.progress = min(max(progress, 0), 1)
        self.averagePace = max(averagePace, 0)
    }
}

public enum ScriptSort: String, Codable, Equatable, Sendable, CaseIterable {
    case recent
    case title
    case created

    public var titleLabel: String {
        switch self {
        case .recent: "Recent"
        case .title: "Title"
        case .created: "Created"
        }
    }
}

public enum HistoryLog {
    public static func appendVersion(
        existing: [ScriptVersion],
        scriptID: UUID,
        title: String,
        body: String,
        now: Date,
        limit: Int = 40
    ) -> [ScriptVersion] {
        if let last = existing.last(where: { $0.scriptID == scriptID }), last.body == body, last.title == title {
            return existing
        }
        var next = existing
        next.append(ScriptVersion(scriptID: scriptID, title: title, body: body, savedAt: now))
        return trimVersions(next, limit: max(limit, 1))
    }

    public static func trimVersions(_ versions: [ScriptVersion], limit: Int) -> [ScriptVersion] {
        let cap = max(limit, 1)
        var kept: [ScriptVersion] = []
        var counts: [UUID: Int] = [:]
        for version in versions.reversed() {
            let seen = counts[version.scriptID, default: 0]
            if seen < cap {
                kept.append(version)
                counts[version.scriptID] = seen + 1
            }
        }
        return kept.reversed()
    }

    public static func appendSession(
        existing: [SessionRecord],
        session: SessionRecord,
        limit: Int = 200
    ) -> [SessionRecord] {
        var next = existing
        next.append(session)
        let cap = max(limit, 1)
        if next.count > cap {
            next.removeFirst(next.count - cap)
        }
        return next
    }

    public static func pace(words: Int, progress: Double, duration: TimeInterval) -> Double {
        let minutes = duration / 60
        guard minutes > 0.01 else { return 0 }
        let read = Double(max(words, 0)) * min(max(progress, 0), 1)
        return read / minutes
    }
}
