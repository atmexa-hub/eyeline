import AppKit
import CoreText
import EyelineCore
import Foundation
import Observation
import PDFKit
import UniformTypeIdentifiers

@MainActor
@Observable
final class ScriptStore {
    var scripts: [ScriptRecord] = []
    var selectedID: UUID?
    var query = ""
    var folders: [String] = []
    var versions: [ScriptVersion] = []
    var sessions: [SessionRecord] = []
    var sort: ScriptSort = .recent
    var scrollToken = 0
    var scrollUTF16 = 0
    var selectionUTF16 = 0
    var selectionToken = 0

    private var saveTask: Task<Void, Never>?
    private var versionTask: Task<Void, Never>?
    private var loaded = false

    var selected: ScriptRecord? {
        scripts.first { $0.id == selectedID }
    }

    var visible: [ScriptRecord] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered: [ScriptRecord]
        if needle.isEmpty {
            filtered = scripts
        } else {
            filtered = scripts.filter { script in
                script.title.localizedStandardContains(needle)
                    || script.body.localizedStandardContains(needle)
                    || script.folder.localizedStandardContains(needle)
                    || script.tags.contains { $0.localizedStandardContains(needle) }
            }
        }
        let ordered: [ScriptRecord]
        switch sort {
        case .recent:
            ordered = filtered.sorted { ($0.lastOpenedAt ?? $0.updatedAt) > ($1.lastOpenedAt ?? $1.updatedAt) }
        case .title:
            ordered = filtered.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .created:
            ordered = filtered.sorted { $0.createdAt > $1.createdAt }
        }
        return ordered.sorted { lhs, rhs in
            if lhs.pinned != rhs.pinned { return lhs.pinned && !rhs.pinned }
            return false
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
            folders = library.folders
            versions = library.versions
            sessions = library.sessions
            sort = library.sort
            selectedID = library.selectedID ?? scripts.first?.id
            if selectedID == nil || !scripts.contains(where: { $0.id == selectedID }) {
                selectedID = scripts.first?.id
            }
            var seeded = false
            for script in scripts where !versions.contains(where: { $0.scriptID == script.id }) {
                versions = HistoryLog.appendVersion(
                    existing: versions,
                    scriptID: script.id,
                    title: script.title,
                    body: script.body,
                    now: script.updatedAt
                )
                seeded = true
            }
            if seeded { saveNow() }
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
            updatedAt: now,
            folder: current.folder,
            tags: current.tags
        )
        scripts.insert(copy, at: 0)
        selectedID = copy.id
        scheduleSave()
    }

    func updateTitle(_ title: String) {
        guard let index = selectedIndex else { return }
        let previous = scripts[index].title
        guard previous != title else { return }
        let id = scripts[index].id
        scripts[index].title = title
        scripts[index].updatedAt = Date()
        registerUndo(named: "Rename Script") { store in
            store.replaceTitle(id: id, with: previous)
        }
        scheduleSave()
    }

    func updateBody(_ body: String) {
        guard let index = selectedIndex else { return }
        scripts[index].body = body
        scripts[index].updatedAt = Date()
        scheduleSave()
        scheduleVersion()
    }

    func noteOpened(_ id: UUID?) {
        guard let id, let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        scripts[index].lastOpenedAt = Date()
        scheduleSave()
    }

    func setPinned(_ id: UUID, pinned: Bool) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        scripts[index].pinned = pinned
        scheduleSave()
    }

    func addFolder(_ name: String) {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, !folders.contains(cleaned) else { return }
        folders.append(cleaned)
        folders.sort { $0.localizedStandardCompare($1) == .orderedAscending }
        scheduleSave()
    }

    func move(_ id: UUID, toFolder folder: String) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        scripts[index].folder = folder
        if !folder.isEmpty, !folders.contains(folder) {
            folders.append(folder)
        }
        scheduleSave()
    }

    func addTag(_ tag: String, to id: UUID) {
        let cleaned = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        if !scripts[index].tags.contains(cleaned) {
            scripts[index].tags.append(cleaned)
            scheduleSave()
        }
    }

    func removeTag(_ tag: String, from id: UUID) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        scripts[index].tags.removeAll { $0 == tag }
        scheduleSave()
    }

    func versions(for id: UUID) -> [ScriptVersion] {
        versions.filter { $0.scriptID == id }.sorted { $0.savedAt > $1.savedAt }
    }

    func sessions(for id: UUID) -> [SessionRecord] {
        sessions.filter { $0.scriptID == id }.sorted { $0.startedAt > $1.startedAt }
    }

    var recentSessions: [SessionRecord] {
        sessions.sorted { $0.startedAt > $1.startedAt }
    }

    func snapshotSelected() {
        guard let script = selected else { return }
        versions = HistoryLog.appendVersion(
            existing: versions,
            scriptID: script.id,
            title: script.title,
            body: script.body,
            now: Date()
        )
        scheduleSave()
    }

    func restore(_ version: ScriptVersion) {
        snapshotSelected()
        guard let index = scripts.firstIndex(where: { $0.id == version.scriptID }) else { return }
        scripts[index].title = version.title
        scripts[index].body = version.body
        scripts[index].updatedAt = Date()
        selectedID = version.scriptID
        scheduleSave()
    }

    func record(_ session: SessionRecord) {
        sessions = HistoryLog.appendSession(existing: sessions, session: session)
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
        let script = scripts[index]
        scripts.remove(at: index)
        if selectedID == id {
            selectedID = scripts.first?.id
        }
        registerUndo(named: "Delete Script") { store in
            store.insertRestored(script, at: index)
        }
        scheduleSave()
    }

    func confirmDelete(_ id: UUID) {
        delete(id)
    }

    func importFile(at url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        do {
            let body = try Self.readText(at: url)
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
        let markdown = UTType(filenameExtension: "md") ?? .plainText
        let docx = UTType(filenameExtension: "docx") ?? .data
        panel.allowedContentTypes = [.plainText, markdown, .rtf, .pdf, docx]
        panel.nameFieldStringValue = sanitizedFilename(script.title) + ".txt"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Self.writeExport(script.body, to: url)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t export the script"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        let library = ScriptLibrary(
            version: 2,
            scripts: scripts,
            selectedID: selectedID,
            folders: folders,
            versions: versions,
            sessions: sessions,
            sort: sort
        )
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

    private func replaceTitle(id: UUID, with title: String) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        let previous = scripts[index].title
        scripts[index].title = title
        scripts[index].updatedAt = Date()
        registerUndo(named: "Rename Script") { store in
            store.replaceTitle(id: id, with: previous)
        }
        scheduleSave()
    }

    private func insertRestored(_ script: ScriptRecord, at index: Int) {
        let index = min(max(0, index), scripts.count)
        scripts.insert(script, at: index)
        selectedID = script.id
        registerUndo(named: "Delete Script") { store in
            store.delete(script.id)
        }
        scheduleSave()
    }

    private func registerUndo(named name: String, _ handler: @escaping (ScriptStore) -> Void) {
        let undo = NSApp.keyWindow?.undoManager ?? NSApp.mainWindow?.undoManager
        undo?.registerUndo(withTarget: self) { store in
            MainActor.assumeIsolated {
                handler(store)
            }
        }
        undo?.setActionName(name)
    }

    private func scheduleVersion() {
        versionTask?.cancel()
        versionTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard !Task.isCancelled else { return }
            self.snapshotSelected()
        }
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
        versions = HistoryLog.appendVersion(
            existing: [],
            scriptID: script.id,
            title: script.title,
            body: script.body,
            now: now
        )
        saveNow()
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

    private static func readText(at url: URL) throws -> String {
        let ext = url.pathExtension.lowercased()
        if ext == "rtf" {
            let attributed = try NSAttributedString(
                url: url,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            )
            return attributed.string
        }
        if ext == "pdf" {
            guard let document = PDFDocument(url: url), let text = document.string, !text.isEmpty else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return text
        }
        if ext == "docx" {
            let attributed = try NSAttributedString(
                url: url,
                options: [.documentType: NSAttributedString.DocumentType.officeOpenXML],
                documentAttributes: nil
            )
            return attributed.string
        }
        if let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        return try String(contentsOf: url, encoding: .utf16)
    }

    private static func writeExport(_ text: String, to url: URL) throws {
        switch url.pathExtension.lowercased() {
        case "rtf":
            let attributed = NSAttributedString(string: text)
            let range = NSRange(location: 0, length: attributed.length)
            let data = try attributed.data(from: range, documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
            try data.write(to: url, options: .atomic)
        case "docx":
            let attributed = NSAttributedString(string: text)
            let range = NSRange(location: 0, length: attributed.length)
            let data = try attributed.data(
                from: range,
                documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML]
            )
            try data.write(to: url, options: .atomic)
        case "pdf":
            try writePDF(text, to: url)
        default:
            try text.data(using: .utf8)?.write(to: url, options: .atomic)
        }
    }

    private static func writePDF(_ text: String, to url: URL) throws {
        let pageWidth: CGFloat = 612
        let pageHeight: CGFloat = 792
        let margin: CGFloat = 54
        let font = NSFont.systemFont(ofSize: 12)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 4
        let attributed = NSAttributedString(string: text, attributes: [
            .font: font,
            .paragraphStyle: style,
            .foregroundColor: NSColor.black,
        ])
        let framesetter = CTFramesetterCreateWithAttributedString(attributed)
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let frameRect = CGRect(x: 0, y: 0, width: pageWidth - margin * 2, height: pageHeight - margin * 2)
        let path = CGPath(rect: frameRect, transform: nil)
        var index = 0
        var guardrail = 0
        while index < attributed.length, guardrail < 400 {
            guardrail += 1
            context.beginPDFPage(nil)
            context.saveGState()
            context.translateBy(x: margin, y: margin)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: index, length: 0), path, nil)
            CTFrameDraw(frame, context)
            let visible = CTFrameGetVisibleStringRange(frame)
            context.restoreGState()
            context.endPDFPage()
            if visible.length <= 0 { break }
            index += visible.length
        }
        context.closePDF()
        try (data as Data).write(to: url, options: .atomic)
    }
}
