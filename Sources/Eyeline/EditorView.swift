import AppKit
import EyelineCore
import SwiftUI
import UniformTypeIdentifiers

struct EditorView: View {
    /// NSItemProvider calls this off the main thread. Decode there, then hop to import.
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

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 196, ideal: 228, max: 280)
        } content: {
            editor
        } detail: {
            cues
                .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 280)
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar {
            ToolbarItem(placement: .principal) {
                EyelineProminentButton(
                    title: model.session.isPresenting ? "Stop" : "Start",
                    systemName: model.session.isPresenting ? "stop.fill" : "play.fill"
                ) {
                    if model.session.isPresenting {
                        model.session.stop()
                    } else {
                        model.session.start()
                    }
                }
                .disabled(model.scripts.selected == nil && !model.session.isPresenting)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    model.scripts.insertDivider()
                } label: {
                    Image(systemName: "minus.rectangle")
                }
                .help("Insert Divider")
                .disabled(model.scripts.selected == nil)
                SettingsLink {
                    Image(systemName: "gearshape")
                }
                .help("Settings")
            }
        }
        .background(CaptureShield(role: "editor"))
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
                    .strokeBorder(Color.accentColor.opacity(0.8), lineWidth: 2)
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
    }

    private var sidebar: some View {
        @Bindable var store = model.scripts
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField("Search", text: $store.query)
                    .textFieldStyle(.roundedBorder)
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
                    Label("No Matches", systemImage: "magnifyingglass")
                } description: {
                    Text("Try another title or phrase.")
                }
                .frame(maxHeight: .infinity)
            } else {
                List(selection: $store.selectedID) {
                    ForEach(store.visible) { script in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(script.title.isEmpty ? "Untitled" : script.title)
                                .font(.system(size: 13, weight: .medium))
                                .lineLimit(1)
                            Text(script.updatedAt, format: .relative(presentation: .named))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .tag(script.id as UUID?)
                        .contextMenu {
                            Button("Duplicate") { store.duplicate(script.id) }
                            Button("Delete", role: .destructive) { store.confirmDelete(script.id) }
                        }
                    }
                }
                .listStyle(.sidebar)
            }
        }
    }

    @ViewBuilder
    private var editor: some View {
        if let script = model.scripts.selected {
            VStack(spacing: 0) {
                TextField("Title", text: titleBinding)
                    .textFieldStyle(.plain)
                    .font(.system(size: 22, weight: .semibold))
                    .padding(.horizontal, 22)
                    .padding(.top, 18)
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
                Label("No Script", systemImage: "text.alignleft")
            } description: {
                Text("Create a script, or drop a text file here.")
            } actions: {
                Button("New Script") { model.scripts.newScript() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private var cues: some View {
        let parsed = ScriptMarkup.parse(model.scripts.selected?.body ?? "")
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Cues")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("\(parsed.cues.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 8)
            if parsed.cues.isEmpty {
                Text("Start a line with # or --- to mark a cue.")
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
                Label("Insert Divider", systemImage: "minus")
            }
            .buttonStyle(.borderless)
            .disabled(model.scripts.selected == nil)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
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
}
