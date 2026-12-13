import AppKit
import EyelineCore
import SwiftUI
import UniformTypeIdentifiers

struct EditorView: View {
    private nonisolated static func importDroppedFile(_ data: Data?, _: Error?) {
        guard
            let data,
            let url = URL(dataRepresentation: data, relativeTo: nil)
        else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                AppModel.shared.scripts.importFile(at: url)
            }
        }
    }

    @Environment(AppModel.self) private var model
    @State private var dropTargeted = false
    @State private var inspector: InspectorTab = .sections

    private var showOnboarding: Binding<Bool> {
        Binding(
            get: {
                !model.settings.finishedOnboarding
                    && !TourDriver.shared.active
                    && !ProcessInfo.processInfo.arguments.contains("--tour")
            },
            set: { showing in
                if !showing { model.settings.finishedOnboarding = true }
            }
        )
    }

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            library
                .navigationSplitViewColumnWidth(min: 220, ideal: 248, max: 320)
        } content: {
            editor
        } detail: {
            inspectorColumn
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 340)
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar { toolbar }
        .background(CaptureShield(role: "editor"))
        .background(WindowRestorer())
        .preferredColorScheme(colorScheme)
        .tint(Color(red: 0.16, green: 0.55, blue: 0.52))
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadDataRepresentation(
                forTypeIdentifier: UTType.fileURL.identifier,
                completionHandler: Self.importDroppedFile
            )
            return true
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(0.85), lineWidth: 2)
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if let message = model.scripts.undoMessage {
                undoBanner(message)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: model.scripts.undoMessage)
        .sheet(isPresented: showOnboarding) {
            OnboardingView()
                .environment(model)
        }
    }

    private var colorScheme: ColorScheme? {
        switch model.settings.appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            EyelineProminentButton(
                title: model.session.isRunning ? "Stop" : "Start",
                systemName: model.session.isRunning ? "stop.fill" : "play.fill"
            ) {
                togglePrompter()
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                model.scripts.newScript()
            } label: {
                Image(systemName: "square.and.pencil")
            }
            .help("New Script")
            Button {
                model.scripts.insertDivider()
            } label: {
                Image(systemName: "minus.rectangle")
            }
            .help("Insert Section")
            .disabled(model.scripts.selected == nil)
            Picker("Mode", selection: model.binding(\.floating)) {
                Image(systemName: "rectangle.topthird.inset.filled").tag(false)
                Image(systemName: "macwindow").tag(true)
            }
            .pickerStyle(.segmented)
            .help(model.settings.floating ? "Floating window" : "Notch")
            .frame(width: 88)
            SettingsLink {
                Image(systemName: "gearshape")
            }
            .help("Settings")
        }
    }

    private var library: some View {
        @Bindable var store = model.scripts
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    TextField("Search", text: $store.query)
                        .textFieldStyle(.roundedBorder)
                    Button {
                        store.newScript()
                    } label: {
                        Image(systemName: "plus")
                            .frame(width: 24, height: 22)
                    }
                    .buttonStyle(.borderless)
                    .help("New Script")
                }
                HStack {
                    Picker("Sort", selection: $store.sort) {
                        ForEach(LibrarySort.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    Spacer()
                    Menu {
                        Button("All folders") { store.folderFilter = "" }
                        if !store.folders.isEmpty { Divider() }
                        ForEach(store.folders, id: \.self) { folder in
                            Button(folder) { store.folderFilter = folder }
                        }
                    } label: {
                        Text(store.folderFilter.isEmpty ? "Folders" : store.folderFilter)
                            .lineLimit(1)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(maxWidth: 110)
                }
                if !store.allTags.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            tagChip("All", selected: store.tagFilter.isEmpty) { store.tagFilter = "" }
                            ForEach(store.allTags, id: \.self) { tag in
                                tagChip(tag, selected: store.tagFilter == tag) {
                                    store.tagFilter = store.tagFilter == tag ? "" : tag
                                }
                            }
                        }
                    }
                    .frame(height: 24)
                }
            }
            .padding(12)
            if store.scripts.isEmpty {
                ContentUnavailableView {
                    Label("No Scripts", systemImage: "text.page")
                } description: {
                    Text("Create one, or drop a text, Markdown, RTF, Word, or PDF file.")
                } actions: {
                    Button("New Script") { store.newScript() }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxHeight: .infinity)
            } else if store.visible.isEmpty {
                ContentUnavailableView {
                    Label("No Matches", systemImage: "magnifyingglass")
                } description: {
                    Text("Try another title, tag, or phrase.")
                }
                .frame(maxHeight: .infinity)
            } else {
                List(selection: $store.selectedID) {
                    ForEach(store.visible) { script in
                        scriptRow(script)
                            .tag(script.id as UUID?)
                            .contextMenu { scriptMenu(script) }
                    }
                }
                .listStyle(.sidebar)
            }
        }
    }

    private func scriptRow(_ script: ScriptRecord) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                if script.pinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Text(script.title.isEmpty ? "Untitled" : script.title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
            }
            HStack(spacing: 6) {
                Text(script.updatedAt, format: .relative(presentation: .named))
                if !script.folder.isEmpty {
                    Text(script.folder)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }

    @ViewBuilder
    private func scriptMenu(_ script: ScriptRecord) -> some View {
        Button(script.pinned ? "Unpin" : "Pin") { model.scripts.togglePin(script.id) }
        Button("Rename…") { rename(script) }
        Button("Duplicate") { model.scripts.duplicate(script.id) }
        Menu("Folder") {
            Button("No folder") { model.scripts.setFolder(script.id, folder: "") }
            Button("New Folder…") { nameFolder(script) }
            ForEach(model.scripts.folders, id: \.self) { folder in
                Button(folder) { model.scripts.setFolder(script.id, folder: folder) }
            }
        }
        Button("Add Tag…") { addTag(script) }
        Divider()
        Button("Delete", role: .destructive) { model.scripts.delete(script.id) }
    }

    private func tagChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var editor: some View {
        if let script = model.scripts.selected {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    TextField("Title", text: titleBinding)
                        .textFieldStyle(.plain)
                        .font(.system(size: 26, weight: .semibold))
                    Spacer(minLength: 12)
                    startButton
                }
                .padding(.horizontal, 22)
                .padding(.top, 16)
                .padding(.bottom, 6)
                HStack(spacing: 14) {
                    let words = ReadingEstimate.wordCount(script.body)
                    let column = PanelChrome.column(panelWidth: model.settings.width, margin: model.settings.margin).width
                    let seconds = ReadingEstimate.seconds(text: script.body, settings: model.settings, columnWidth: column)
                    Text("\(words) words")
                    Text(readLabel(seconds))
                    Text("\(ScriptMarkup.parse(script.body).cues.count) sections")
                    Spacer()
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 22)
                .padding(.bottom, 8)
                Divider()
                ScriptTextEditor(
                    text: bodyBinding,
                    scrollToken: model.scripts.scrollToken,
                    scrollUTF16: model.scripts.scrollUTF16,
                    selectionToken: model.scripts.selectionToken,
                    selectionUTF16: model.scripts.selectionUTF16,
                    onSelection: { location in
                        model.scripts.selectionUTF16 = location
                    }
                )
            }
            .id(script.id)
        } else {
            ContentUnavailableView {
                Label("Nothing selected", systemImage: "text.alignleft")
            } description: {
                Text("Create a script, or drop a file here. Text, Markdown, RTF, Word, and PDF all import.")
            } actions: {
                Button("New Script") { model.scripts.newScript() }
                    .buttonStyle(.borderedProminent)
                Button("Import…") { importScript() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var startButton: some View {
        Button {
            togglePrompter()
        } label: {
            Label(model.session.isRunning ? "Stop" : "Start", systemImage: model.session.isRunning ? "stop.fill" : "play.fill")
                .font(.system(size: 15, weight: .semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .help("Start or stop (⌘↩)")
        .disabled(model.scripts.selected == nil && !model.session.isRunning)
    }

    private var inspectorColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            Picker("Inspector", selection: $inspector) {
                Text("Sections").tag(InspectorTab.sections)
                Text("History").tag(InspectorTab.history)
                Text("Sessions").tag(InspectorTab.sessions)
            }
            .pickerStyle(.segmented)
            .padding(12)
            switch inspector {
            case .sections:
                cues
            case .history:
                history
            case .sessions:
                allSessions
            }
        }
    }

    private var cues: some View {
        let parsed = ScriptMarkup.parse(model.scripts.selected?.body ?? "")
        return VStack(alignment: .leading, spacing: 0) {
            if parsed.cues.isEmpty {
                Text("Start a line with # or --- to mark a section.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                Spacer()
            } else {
                List(parsed.cues) { cue in
                    Button {
                        model.session.focusCue(cue)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Circle()
                                .fill(model.session.currentCueID == cue.id ? Color.accentColor : Color.secondary.opacity(0.35))
                                .frame(width: 6, height: 6)
                            Text(cue.title)
                                .font(.system(size: 13))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.plain)
            }
            Divider()
            Button {
                model.scripts.insertDivider()
            } label: {
                Label("Insert Section", systemImage: "minus")
            }
            .buttonStyle(.borderless)
            .disabled(model.scripts.selected == nil)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var history: some View {
        let script = model.scripts.selected
        let sessions = script.map { model.scripts.sessions(for: $0.id) } ?? []
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Sessions")
                    .font(.system(size: 13, weight: .semibold))
                if sessions.isEmpty {
                    Text("A session is saved here when you finish a read.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(sessions) { log in
                        sessionRow(log)
                    }
                }
                Divider()
                Text("Versions")
                    .font(.system(size: 13, weight: .semibold))
                if script?.versions.isEmpty != false {
                    Text("Earlier drafts appear as you edit, a little while apart.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else if let script {
                    ForEach(Array(script.versions.reversed())) { version in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(version.savedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(version.body.split(whereSeparator: \.isNewline).first.map(String.init) ?? "Empty")
                                .font(.system(size: 13))
                                .lineLimit(2)
                            Button("Restore") {
                                model.scripts.restore(version: version, scriptID: script.id)
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var allSessions: some View {
        let logs = model.scripts.recentSessions
        return Group {
            if logs.isEmpty {
                ContentUnavailableView {
                    Label("No sessions yet", systemImage: "clock")
                } description: {
                    Text("Every read is kept on this Mac: when, how long, how far you got, and the pace.")
                }
            } else {
                List(logs) { log in
                    Button {
                        model.scripts.selectedID = log.scriptID
                        inspector = .history
                    } label: {
                        sessionRow(log)
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.plain)
            }
        }
    }

    private func sessionRow(_ log: PromptSessionLog) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(log.scriptTitle.isEmpty ? "Untitled" : log.scriptTitle)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
            Text(log.startedAt.formatted(date: .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("\(duration(log.duration)) · \(Int((log.progress * 100).rounded()))% · \(Int(log.wordsPerMinute.rounded())) wpm")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !log.cueTitle.isEmpty {
                Text(log.cueTitle)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }

    private func undoBanner(_ message: String) -> some View {
        HStack(spacing: 12) {
            Text(message)
                .font(.system(size: 13, weight: .medium))
            Button("Undo") { model.scripts.undoDelete() }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .overlay {
            Capsule().strokeBorder(.separator, lineWidth: 0.5)
        }
    }

    private func readLabel(_ seconds: Double) -> String {
        if seconds < 90 {
            return "\(max(1, Int(seconds.rounded()))) sec"
        }
        let minutes = Int((seconds / 60).rounded())
        return "\(minutes) min"
    }

    private func duration(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func togglePrompter() {
        if model.session.isRunning {
            model.session.stop()
        } else {
            model.session.start()
        }
    }

    private var titleBinding: Binding<String> {
        Binding(
            get: { model.scripts.selected?.title ?? "" },
            set: { model.scripts.updateTitle($0) }
        )
    }

    private var bodyBinding: Binding<String> {
        Binding(
            get: { model.scripts.selected?.body ?? "" },
            set: { model.scripts.updateBody($0) }
        )
    }

    private func rename(_ script: ScriptRecord) {
        prompt("Rename Script", value: script.title) { model.scripts.rename(script.id, to: $0) }
    }

    private func addTag(_ script: ScriptRecord) {
        prompt("Add Tag", value: "") { model.scripts.addTag(script.id, tag: $0) }
    }

    private func nameFolder(_ script: ScriptRecord) {
        prompt("Folder Name", value: script.folder) { model.scripts.setFolder(script.id, folder: $0) }
    }

    private func prompt(_ title: String, value: String, apply: (String) -> Void) {
        let alert = NSAlert()
        alert.messageText = title
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = value
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        apply(field.stringValue)
    }

    private func importScript() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = DocumentKind.importTypes
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.scripts.importFile(at: url)
    }
}

private enum InspectorTab: Hashable {
    case sections
    case history
    case sessions
}
