import AppKit
import EyelineCore
import Foundation
import Observation
import UniformTypeIdentifiers

enum LibrarySort: String, CaseIterable, Identifiable {
    case updated
    case title
    case created

    var id: String { rawValue }

    var title: String {
        switch self {
        case .updated: "Recent"
        case .title: "Title"
        case .created: "Created"
        }
    }
}

@MainActor
@Observable
final class ScriptStore {
    var scripts: [ScriptRecord] = []
    var sessions: [PromptSessionLog] = []
    var selectedID: UUID?
    var query = ""
    var sort: LibrarySort = .updated
    var folderFilter = ""
    var tagFilter = ""
    var scrollToken = 0
    var scrollUTF16 = 0
    var selectionUTF16 = 0
    var selectionToken = 0
    var undoMessage: String?

    private var saveTask: Task<Void, Never>?
    private var loaded = false
    private var undoScript: ScriptRecord?
    private var undoIndex = 0
    private var snapshotClock: [UUID: Date] = [:]

    var selected: ScriptRecord? {
        scripts.first { $0.id == selectedID }
    }

    var folders: [String] {
        Array(Set(scripts.map(\.folder).filter { !$0.isEmpty })).sorted()
    }

    var allTags: [String] {
        Array(Set(scripts.flatMap(\.tags))).sorted()
    }

    var recentSessions: [PromptSessionLog] {
        sessions.sorted { $0.startedAt > $1.startedAt }
    }

    func sessions(for scriptID: UUID) -> [PromptSessionLog] {
        recentSessions.filter { $0.scriptID == scriptID }
    }

    var visible: [ScriptRecord] {
        var items = scripts
        if !folderFilter.isEmpty {
            items = items.filter { $0.folder == folderFilter }
        }
        if !tagFilter.isEmpty {
            items = items.filter { $0.tags.contains(tagFilter) }
        }
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !needle.isEmpty {
            items = items.filter {
                $0.title.localizedStandardContains(needle)
                    || $0.body.localizedStandardContains(needle)
                    || $0.folder.localizedStandardContains(needle)
                    || $0.tags.contains { $0.localizedStandardContains(needle) }
            }
        }
        let pinned = ordered(items.filter(\.pinned))
        let rest = ordered(items.filter { !$0.pinned })
        return pinned + rest
    }

    private func ordered(_ items: [ScriptRecord]) -> [ScriptRecord] {
        switch sort {
        case .updated:
            items.sorted { $0.updatedAt > $1.updatedAt }
        case .title:
            items.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .created:
            items.sorted { $0.createdAt > $1.createdAt }
        }
    }

    func load() {
        guard !loaded else { return }
        loaded = true
        let url = Self.fileURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            seed()
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let library = try JSONDecoder().decode(ScriptLibrary.self, from: data)
            scripts = library.scripts
            sessions = library.sessions
            selectedID = library.selectedID ?? scripts.first?.id
            if selectedID == nil || !scripts.contains(where: { $0.id == selectedID }) {
                selectedID = scripts.first?.id
            }
        } catch {
            let broken = url.deletingLastPathComponent().appendingPathComponent("scripts-unreadable.json")
            try? FileManager.default.removeItem(at: broken)
            try? FileManager.default.moveItem(at: url, to: broken)
            seed()
        }
    }

    func newScript() {
        let now = Date()
        let script = ScriptRecord(
            id: UUID(),
            title: "Untitled",
            body: "# Open\n",
            createdAt: now,
            updatedAt: now
        )
        scripts.insert(script, at: 0)
        selectedID = script.id
        scheduleSave()
    }

    func duplicateSelected() {
        guard let id = selectedID else { return }
        duplicate(id)
    }

    func duplicate(_ id: UUID) {
        guard let current = scripts.first(where: { $0.id == id }) else { return }
        let now = Date()
        let copy = ScriptRecord(
            id: UUID(),
            title: current.title + " Copy",
            body: current.body,
            createdAt: now,
            updatedAt: now
        )
        scripts.insert(copy, at: 0)
        selectedID = copy.id
        scheduleSave()
    }

    func updateTitle(_ title: String) {
        guard let index = selectedIndex else { return }
        scripts[index].title = title
        scripts[index].updatedAt = Date()
        scheduleSave()
    }

    func updateBody(_ body: String) {
        guard let index = selectedIndex else { return }
        let previous = scripts[index].body
        if previous != body {
            captureVersion(at: index, body: previous, title: scripts[index].title)
        }
        scripts[index].body = body
        scripts[index].updatedAt = Date()
        scheduleSave()
    }

    func togglePin(_ id: UUID) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        scripts[index].pinned.toggle()
        scripts[index].updatedAt = Date()
        scheduleSave()
    }

    func rename(_ id: UUID, to title: String) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        scripts[index].title = cleaned.isEmpty ? "Untitled" : cleaned
        scripts[index].updatedAt = Date()
        scheduleSave()
    }

    func setFolder(_ id: UUID, folder: String) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        scripts[index].folder = folder.trimmingCharacters(in: .whitespacesAndNewlines)
        scripts[index].updatedAt = Date()
        scheduleSave()
    }

    func addTag(_ id: UUID, tag: String) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        let cleaned = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, !scripts[index].tags.contains(cleaned) else { return }
        scripts[index].tags.append(cleaned)
        scripts[index].updatedAt = Date()
        scheduleSave()
    }

    func removeTag(_ id: UUID, tag: String) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        scripts[index].tags.removeAll { $0 == tag }
        scheduleSave()
    }

    func restore(version: ScriptVersion, scriptID: UUID) {
        guard let index = scripts.firstIndex(where: { $0.id == scriptID }) else { return }
        captureVersion(at: index, body: scripts[index].body, title: scripts[index].title, force: true)
        scripts[index].body = version.body
        scripts[index].title = version.title
        scripts[index].updatedAt = Date()
        scheduleSave()
    }

    func recordSession(_ log: PromptSessionLog) {
        sessions.insert(log, at: 0)
        if sessions.count > 200 {
            sessions = Array(sessions.prefix(200))
        }
        scheduleSave()
    }

    func undoDelete() {
        guard let script = undoScript else { return }
        let index = min(max(0, undoIndex), scripts.count)
        scripts.insert(script, at: index)
        selectedID = script.id
        undoScript = nil
        undoMessage = nil
        scheduleSave()
    }

    func reveal(utf16: Int) {
        scrollUTF16 = max(0, utf16)
        scrollToken += 1
    }

    func insertDivider() {
        guard let index = selectedIndex else { return }
        let body = scripts[index].body as NSString
        let location = min(max(0, selectionUTF16), body.length)
        let insertion = body.length == 0 ? "---\n" : "\n---\n"
        scripts[index].body = body.replacingCharacters(in: NSRange(location: location, length: 0), with: insertion)
        scripts[index].updatedAt = Date()
        selectionUTF16 = location + (insertion as NSString).length
        selectionToken += 1
        scheduleSave()
    }

    func delete(_ id: UUID) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        undoScript = scripts[index]
        undoIndex = index
        undoMessage = "Deleted “\(scripts[index].title)”"
        scripts.remove(at: index)
        if selectedID == id {
            selectedID = scripts.first?.id
        }
        scheduleSave()
    }

    func confirmDelete(_ id: UUID) {
        guard let script = scripts.first(where: { $0.id == id }) else { return }
        let alert = NSAlert()
        alert.messageText = "Delete “\(script.title)”?"
        alert.informativeText = "This removes the script from this Mac. It is not uploaded anywhere."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            delete(id)
        }
    }

    func importFile(at url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        do {
            let body = try DocumentExchange.read(url: url)
            let now = Date()
            let title = url.deletingPathExtension().lastPathComponent
            let script = ScriptRecord(
                id: UUID(),
                title: title.isEmpty ? "Imported" : title,
                body: body,
                createdAt: now,
                updatedAt: now
            )
            scripts.insert(script, at: 0)
            selectedID = script.id
            scheduleSave()
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t import that file"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    func exportSelected() {
        guard let script = selected else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = DocumentKind.allCases.map(\.contentType)
        panel.nameFieldStringValue = sanitizedFilename(script.title) + ".txt"
        panel.canCreateDirectories = true
        let formats = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 180, height: 24), pullsDown: false)
        for kind in DocumentKind.allCases {
            formats.addItem(withTitle: kind.title)
            formats.lastItem?.representedObject = kind.rawValue
        }
        formats.target = nil
        let label = NSTextField(labelWithString: "Format")
        let row = NSStackView(views: [label, formats])
        row.orientation = .horizontal
        row.frame = NSRect(x: 0, y: 0, width: 260, height: 28)
        panel.accessoryView = row
        formats.action = #selector(ExportFormatWatcher.changed(_:))
        let watcher = ExportFormatWatcher(panel: panel, popup: formats, baseName: sanitizedFilename(script.title))
        formats.target = watcher
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let kind = DocumentKind(rawValue: formats.selectedItem?.representedObject as? String ?? "") ?? .txt
        var destination = url
        if destination.pathExtension.lowercased() != kind.pathExtension {
            destination = destination.deletingPathExtension().appendingPathExtension(kind.pathExtension)
        }
        do {
            try DocumentExchange.write(title: script.title, body: script.body, to: destination, kind: kind)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t export the script"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        let library = ScriptLibrary(version: 2, scripts: scripts, selectedID: selectedID, sessions: sessions)
        do {
            let directory = Self.fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(library)
            try data.write(to: Self.fileURL, options: .atomic)
        } catch {
            NSLog("Eyeline could not save scripts: \(error.localizedDescription)")
        }
    }

    private var selectedIndex: Int? {
        scripts.firstIndex { $0.id == selectedID }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            self.saveNow()
        }
    }

    private func seed() {
        let now = Date()
        let script = ScriptRecord(
            id: UUID(),
            title: SampleScript.title,
            body: SampleScript.body,
            createdAt: now,
            updatedAt: now
        )
        scripts = [script]
        selectedID = script.id
        saveNow()
    }

    private func captureVersion(at index: Int, body: String, title: String, force: Bool = false) {
        let id = scripts[index].id
        let now = Date()
        if !force, let last = snapshotClock[id], now.timeIntervalSince(last) < 45 {
            return
        }
        if scripts[index].versions.last?.body == body { return }
        scripts[index].versions.append(
            ScriptVersion(id: UUID(), savedAt: now, title: title, body: body)
        )
        if scripts[index].versions.count > 40 {
            scripts[index].versions.removeFirst(scripts[index].versions.count - 40)
        }
        snapshotClock[id] = now
    }

    private func sanitizedFilename(_ title: String) -> String {
        let cleaned = title.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Script" : cleaned
    }

    private static var fileURL: URL {
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Eyeline", isDirectory: true).appendingPathComponent("scripts.json")
    }
}

private final class ExportFormatWatcher: NSObject {
    let panel: NSSavePanel
    let popup: NSPopUpButton
    let baseName: String

    init(panel: NSSavePanel, popup: NSPopUpButton, baseName: String) {
        self.panel = panel
        self.popup = popup
        self.baseName = baseName
    }

    @MainActor @objc func changed(_ sender: NSPopUpButton) {
        let raw = sender.selectedItem?.representedObject as? String ?? "txt"
        let ext = DocumentKind(rawValue: raw)?.pathExtension ?? "txt"
        panel.nameFieldStringValue = baseName + "." + ext
    }
}
