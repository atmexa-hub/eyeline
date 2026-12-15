import AppKit
import EyelineCore
import SwiftUI
import UniformTypeIdentifiers

private enum InspectorTab: String, CaseIterable, Identifiable {
    case cues = "Sections"
    case versions = "Versions"
    case sessions = "Sessions"
    var id: String { rawValue }
}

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
    @State private var showOnboarding = false
    @State private var showSessions = false
    @State private var inspector: InspectorTab = .cues
    @State private var folderName = ""
    @State private var namingFolder = false
    @State private var tagName = ""
    @State private var namingTag = false

    private var touring: Bool {
        ProcessInfo.processInfo.arguments.contains("--tour")
    }

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 210, ideal: 248, max: 320)
        } content: {
            editor
        } detail: {
            inspectorColumn
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 320)
        }
        .navigationSplitViewStyle(.balanced)
        .tint(EyelineTint.copper)
        .preferredColorScheme(colorScheme)
        .toolbar { toolbar }
        .background(CaptureShield(role: "editor"))
        .background(WindowRestorer())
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
                    .strokeBorder(EyelineTint.copper.opacity(0.85), lineWidth: 2)
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $showOnboarding) {
            OnboardingView()
        }
        .sheet(isPresented: $showSessions) {
            RecentSessionsView()
                .environment(model)
        }
        .alert("New Folder", isPresented: $namingFolder) {
            TextField("Name", text: $folderName)
            Button("Create") { model.scripts.addFolder(folderName) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Add Tag", isPresented: $namingTag) {
            TextField("Tag", text: $tagName)
            Button("Add") {
                if let id = model.scripts.selectedID {
                    model.scripts.addTag(tagName, to: id)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .onAppear {
            let testing = ProcessInfo.processInfo.arguments.contains("--uitest")
                || ProcessInfo.processInfo.environment["EYELINE_UITEST"] == "1"
            guard !touring, !testing, !UserDefaults.standard.bool(forKey: "eyeline.onboarding.done") else { return }
            showOnboarding = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .eyelineShowOnboarding)) { _ in
            showOnboarding = true
        }
        .onChange(of: model.scripts.selectedID) { _, id in
            model.scripts.noteOpened(id)
            if model.session.phase == .live {
                model.session.restart()
            }
        }
    }

    private var colorScheme: ColorScheme? {
        switch model.settings.interfaceStyle {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Button {
                if model.session.isPresenting {
                    model.session.stop()
                } else {
                    model.session.start()
                }
            } label: {
                Label(model.session.isPresenting ? "Stop" : "Start", systemImage: model.session.isPresenting ? "stop.fill" : "play.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(minWidth: 88)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .help("Start (⌘↩)")
            .disabled(model.scripts.selected == nil && !model.session.isPresenting)
        }
        ToolbarItem(placement: .automatic) {
            Button("Resume") {
                model.session.start(resume: true)
            }
            .disabled(model.session.isPresenting || model.session.storedOffset() == nil)
            .help("Resume where you left off")
        }
        ToolbarItem(placement: .automatic) {
            Picker("Mode", selection: model.binding(\.floating)) {
                Text("Notch").tag(false)
                Text("Floating").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(width: 180)
            .help("Where the prompter sits")
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                model.scripts.insertDivider()
            } label: {
                Image(systemName: "text.insert")
            }
            .help("Insert Section")
            .disabled(model.scripts.selected == nil)
            Button {
                showSessions = true
            } label: {
                Image(systemName: "clock")
            }
            .help("Recent Sessions")
            SettingsLink {
                Image(systemName: "gearshape")
            }
            .help("Settings")
        }
    }

    private var sidebar: some View {
        @Bindable var store = model.scripts
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField("Search", text: $store.query)
                    .textFieldStyle(.roundedBorder)
                Menu {
                    Picker("Sort", selection: $store.sort) {
                        ForEach(ScriptSort.allCases, id: \.self) { sort in
                            Text(sort.titleLabel).tag(sort)
                        }
                    }
                    Divider()
                    Button("New Folder…") {
                        folderName = ""
                        namingFolder = true
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease")
                        .frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton)
                .frame(width: 28)
                Button {
                    store.newScript()
                } label: {
                    Image(systemName: "square.and.pencil")
                        .frame(width: 28, height: 24)
                }
                .buttonStyle(.borderless)
                .help("New Script")
            }
            .padding(12)
            if store.visible.isEmpty {
                ContentUnavailableView {
                    Label(store.scripts.isEmpty ? "No Scripts" : "No Matches", systemImage: store.scripts.isEmpty ? "text.alignleft" : "magnifyingglass")
                } description: {
                    Text(store.scripts.isEmpty ? "Create a script or drop a file here." : "Try another title, tag, or phrase.")
                }
                .frame(maxHeight: .infinity)
            } else {
                List(selection: $store.selectedID) {
                    if store.visible.contains(where: \.pinned) {
                        Section("Pinned") {
                            ForEach(store.visible.filter(\.pinned)) { script in
                                scriptRow(script, store: store)
                            }
                        }
                    }
                    let folders = store.folders.filter { folder in
                        store.visible.contains { $0.folder == folder && !$0.pinned }
                    }
                    ForEach(folders, id: \.self) { folder in
                        Section(folder) {
                            ForEach(store.visible.filter { $0.folder == folder && !$0.pinned }) { script in
                                scriptRow(script, store: store)
                            }
                        }
                    }
                    let loose = store.visible.filter { $0.folder.isEmpty && !$0.pinned }
                    if !loose.isEmpty {
                        Section(folders.isEmpty && !store.visible.contains(where: \.pinned) ? "" : "Scripts") {
                            ForEach(loose) { script in
                                scriptRow(script, store: store)
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
            }
        }
    }

    private func scriptRow(_ script: ScriptRecord, store: ScriptStore) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                if script.pinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(EyelineTint.copper)
                }
                Text(script.title.isEmpty ? "Untitled" : script.title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
            }
            HStack(spacing: 6) {
                Text(script.updatedAt, format: .relative(presentation: .named))
                if !script.tags.isEmpty {
                    Text(script.tags.joined(separator: " · "))
                        .lineLimit(1)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .tag(script.id as UUID?)
        .contextMenu {
            Button(script.pinned ? "Unpin" : "Pin") { store.setPinned(script.id, pinned: !script.pinned) }
            Button("Duplicate") { store.duplicate(script.id) }
            Menu("Move to Folder") {
                Button("No Folder") { store.move(script.id, toFolder: "") }
                ForEach(store.folders, id: \.self) { folder in
                    Button(folder) { store.move(script.id, toFolder: folder) }
                }
            }
            Button("Add Tag…") {
                store.selectedID = script.id
                tagName = ""
                namingTag = true
            }
            Divider()
            Button("Delete", role: .destructive) { store.delete(script.id) }
        }
    }

    @ViewBuilder
    private var editor: some View {
        if let script = model.scripts.selected {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Title", text: titleBinding)
                            .textFieldStyle(.plain)
                            .font(.system(size: model.settings.largerText ? 26 : 22, weight: .semibold))
                        Text(statsLine(for: script.body))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 12)
                }
                .padding(.horizontal, 22)
                .padding(.top, 18)
                .padding(.bottom, 10)
                if !script.tags.isEmpty || !script.folder.isEmpty {
                    HStack(spacing: 6) {
                        if !script.folder.isEmpty {
                            chip(script.folder, systemName: "folder")
                        }
                        ForEach(script.tags, id: \.self) { tag in
                            chip(tag, systemName: "tag") {
                                model.scripts.removeTag(tag, from: script.id)
                            }
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 8)
                }
                Divider()
                ScriptTextEditor(
                    text: bodyBinding,
                    scrollToken: model.scripts.scrollToken,
                    scrollUTF16: model.scripts.scrollUTF16,
                    selectionToken: model.scripts.selectionToken,
                    selectionUTF16: model.scripts.selectionUTF16,
                    fontSize: model.settings.largerText ? 19 : 16,
                    onSelection: { location in
                        model.scripts.selectionUTF16 = location
                    }
                )
            }
            .id(script.id)
        } else {
            ContentUnavailableView {
                Label("No Script", systemImage: "text.alignleft")
            } description: {
                Text("Create a script, or drop a text, Markdown, RTF, Word, or PDF file here.")
            } actions: {
                Button("New Script") { model.scripts.newScript() }
                    .buttonStyle(.borderedProminent)
                Button("Show Welcome") { showOnboarding = true }
            }
        }
    }

    private var inspectorColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            Picker("Inspector", selection: $inspector) {
                ForEach(InspectorTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(12)
            .labelsHidden()
            switch inspector {
            case .cues: cues
            case .versions: versions
            case .sessions: scriptSessions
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
                                .fill(model.session.currentCueID == cue.id ? EyelineTint.copper : Color.secondary.opacity(0.35))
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
                Label("Insert Section", systemImage: "text.insert")
            }
            .buttonStyle(.borderless)
            .disabled(model.scripts.selected == nil)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var versions: some View {
        let id = model.scripts.selectedID
        let items = id.map { model.scripts.versions(for: $0) } ?? []
        return Group {
            if items.isEmpty {
                ContentUnavailableView {
                    Label("No Versions Yet", systemImage: "clock.arrow.circlepath")
                } description: {
                    Text("Eyeline keeps a copy after you pause typing, and again when you start prompting.")
                }
            } else {
                List(items) { version in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(version.savedAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.system(size: 12, weight: .semibold))
                        Text(version.body.replacingOccurrences(of: "\n", with: " "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Button("Restore") { model.scripts.restore(version) }
                            .buttonStyle(.borderless)
                            .font(.caption)
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.plain)
            }
        }
    }

    private var scriptSessions: some View {
        let id = model.scripts.selectedID
        let items = id.map { model.scripts.sessions(for: $0) } ?? []
        return Group {
            if items.isEmpty {
                ContentUnavailableView {
                    Label("No Sessions", systemImage: "person.wave.2")
                } description: {
                    Text("Each time you prompt this script, Eyeline records how long you went and how far you got.")
                }
            } else {
                List(items) { session in
                    sessionSummary(session)
                }
                .listStyle(.plain)
            }
        }
    }

    private func sessionSummary(_ session: SessionRecord) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                .font(.system(size: 12, weight: .semibold))
            Text("\(formatDuration(session.duration)) · \(Int((session.progress * 100).rounded()))% · \(Int(session.averagePace.rounded())) wpm")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 4)
    }

    private func chip(_ title: String, systemName: String, remove: (() -> Void)? = nil) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemName)
            Text(title)
            if let remove {
                Button(action: remove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: 11, weight: .medium))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(.quaternary, in: Capsule())
    }

    private func statsLine(for body: String) -> String {
        let words = TextLayout.wordCount(body)
        let metrics = model.settings.layoutMetrics(containerWidth: model.settings.width, viewportHeight: model.settings.height)
        let seconds = TextLayout.readSeconds(text: body, metrics: metrics, pointsPerSecond: max(model.settings.speed, 1))
        let minutes = seconds / 60
        let time: String
        if minutes < 1 {
            time = "\(max(1, Int(seconds.rounded()))) sec"
        } else {
            time = String(format: "%.1f min", minutes)
        }
        let sections = ScriptMarkup.parse(body).cues.count
        return "\(words) words · \(time) at this speed · \(sections) sections"
    }

    private func formatDuration(_ duration: TimeInterval) -> String {
        let total = Int(duration.rounded())
        let minutes = total / 60
        let seconds = total % 60
        if minutes == 0 { return "\(seconds)s" }
        return "\(minutes)m \(seconds)s"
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
}

struct RecentSessionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Recent Sessions")
                    .font(.system(size: 18, weight: .semibold))
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(16)
            if model.scripts.recentSessions.isEmpty {
                ContentUnavailableView {
                    Label("No Sessions Yet", systemImage: "clock")
                } description: {
                    Text("Start a script and Eyeline will keep the date, duration, progress, and pace here.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(model.scripts.recentSessions) { session in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(session.scriptTitle.isEmpty ? "Untitled" : session.scriptTitle)
                                .font(.system(size: 13, weight: .semibold))
                            Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(Int((session.progress * 100).rounded()))%")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Text("\(Int(session.averagePace.rounded())) wpm")
                            .monospacedDigit()
                            .frame(width: 72, alignment: .trailing)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(width: 560, height: 420)
    }
}

struct WindowRestorer: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard let window = view.window else { return }
                window.identifier = NSUserInterfaceItemIdentifier("eyeline.editor")
                WindowMemory.restore(window)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

@MainActor
enum WindowMemory {
    private static let key = "eyeline.editor.frame"
    private static var observing = false

    static func restore(_ window: NSWindow) {
        observe()
        guard !ProcessInfo.processInfo.arguments.contains("--tour") else { return }
        guard let dict = UserDefaults.standard.dictionary(forKey: key),
              let x = dict["x"] as? Double,
              let y = dict["y"] as? Double,
              let w = dict["w"] as? Double,
              let h = dict["h"] as? Double else { return }
        let frame = CGRect(x: x, y: y, width: w, height: h)
        guard frame.width > 400, frame.height > 300 else { return }
        guard NSScreen.screens.contains(where: { $0.frame.intersects(frame) }) else { return }
        window.setFrame(frame, display: true)
    }

    private static func observe() {
        guard !observing else { return }
        observing = true
        NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: nil,
            queue: .main,
            using: save
        )
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification,
            object: nil,
            queue: .main,
            using: save
        )
    }

    private nonisolated static func save(_ note: Notification) {
        // The observer is queued on the main thread. The notification itself is not Sendable.
        nonisolated(unsafe) let posted = note
        MainActor.assumeIsolated {
            guard let window = posted.object as? NSWindow,
                  window.identifier?.rawValue == "eyeline.editor",
                  !ProcessInfo.processInfo.arguments.contains("--tour") else { return }
            let frame = window.frame
            UserDefaults.standard.set(
                ["x": frame.origin.x, "y": frame.origin.y, "w": frame.size.width, "h": frame.size.height],
                forKey: key
            )
        }
    }
}
