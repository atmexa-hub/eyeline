import AppKit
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
    var scrollToken = 0
    var scrollUTF16 = 0
    var selectionUTF16 = 0
    var selectionToken = 0

    private var saveTask: Task<Void, Never>?
    private var loaded = false

    var selected: ScriptRecord? {
        scripts.first { $0.id == selectedID }
    }

    var visible: [ScriptRecord] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let ordered = scripts.sorted { $0.updatedAt > $1.updatedAt }
        guard !needle.isEmpty else { return ordered }
        return ordered.filter {
            $0.title.localizedStandardContains(needle) || $0.body.localizedStandardContains(needle)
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
        scripts[index].body = body
        scripts[index].updatedAt = Date()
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
        scripts.removeAll { $0.id == id }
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
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = sanitizedFilename(script.title) + ".txt"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try script.body.data(using: .utf8)?.write(to: url, options: .atomic)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t export the script"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        let library = ScriptLibrary(version: 1, scripts: scripts, selectedID: selectedID)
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
        if let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        return try String(contentsOf: url, encoding: .utf16)
    }
}
