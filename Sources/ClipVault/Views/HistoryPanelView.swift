import SwiftUI
import ClipVaultCore

struct HistoryPanelView: View {
    @ObservedObject var model: AppModel
    var onPaste: (ClipItem, Bool) -> Void
    var onClose: () -> Void
    var onOpenSettings: () -> Void

    @FocusState private var searchFocused: Bool
    @State private var hoveredID: UUID?
    @State private var showClearDialog = false

    private var pinnedItems: [ClipItem] { model.pinnedItems }
    private var recentItems: [ClipItem] { model.recentItems }

    var body: some View {
        ZStack {
            PanelBackground()
            LinearGradient(
                colors: [Color.white.opacity(0.06), Color.clear],
                startPoint: .top,
                endPoint: .center
            )
            VStack(spacing: 0) {
                header
                Divider().opacity(0.4)
                content
                Divider().opacity(0.4)
                footer
            }
        }
        .frame(width: PanelLayout.width, height: PanelLayout.height)
        .clipShape(RoundedRectangle(cornerRadius: PanelLayout.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: PanelLayout.cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
        )
        .onAppear {
            focusSearch()
        }
        .onChange(of: model.sessionToken) { _, _ in
            focusSearch()
        }
        .onChange(of: model.searchText) { _, _ in
            model.ensureSelection()
        }
        .onChange(of: model.filter) { _, _ in
            model.ensureSelection()
        }
        .confirmationDialog(
            "Clear Clipboard History",
            isPresented: $showClearDialog,
            titleVisibility: .visible
        ) {
            Button("Clear Unpinned", role: .destructive) {
                model.clearHistory(keepingPinned: true)
            }
            Button("Clear Everything", role: .destructive) {
                model.clearHistory(keepingPinned: false)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Pinned items are kept unless you clear everything.")
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    TextField("Search clipboard history", text: $model.searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .focused($searchFocused)
                    if !model.searchText.isEmpty {
                        Button {
                            model.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
                )

                Button {
                    model.isPaused.toggle()
                } label: {
                    Image(systemName: model.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .background(
                            Circle().fill(model.isPaused ? Color.orange.opacity(0.18) : Color.primary.opacity(0.06))
                        )
                        .foregroundStyle(model.isPaused ? Color.orange : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(model.isPaused ? "Resume history" : "Pause history")

                Button {
                    if !model.store.items.isEmpty { showClearDialog = true }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.primary.opacity(0.06)))
                        .foregroundStyle(Color.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear history")
                .disabled(model.store.items.isEmpty)
            }

            HStack(spacing: 6) {
                ForEach(ClipFilter.allCases) { filter in
                    FilterChip(title: filter.title, isSelected: model.filter == filter) {
                        model.filter = filter
                    }
                }
                Spacer(minLength: 0)
            }

            if model.isPaused {
                banner(
                    icon: "pause.circle.fill",
                    tint: .orange,
                    text: "History paused — new copies won't be saved",
                    actionTitle: "Resume"
                ) {
                    model.isPaused = false
                }
            } else if model.autoPaste && !model.accessibilityGranted {
                banner(
                    icon: "exclamationmark.triangle.fill",
                    tint: .yellow,
                    text: "Accessibility access is needed for auto-paste",
                    actionTitle: "Enable"
                ) {
                    model.requestAccessibilityPermission()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private func banner(
        icon: String,
        tint: Color,
        text: String,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11))
            Text(text)
                .font(.system(size: 11))
                .lineLimit(1)
            Spacer(minLength: 4)
            Button(actionTitle, action: action)
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tint.opacity(0.12))
        )
    }

    // MARK: - List

    private var content: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 3) {
                    if pinnedItems.isEmpty && recentItems.isEmpty {
                        emptyState
                    } else {
                        if !pinnedItems.isEmpty {
                            sectionHeader("Pinned", count: pinnedItems.count)
                            ForEach(pinnedItems) { item in
                                row(item)
                            }
                        }
                        if !recentItems.isEmpty {
                            if !pinnedItems.isEmpty {
                                sectionHeader("Recent", count: recentItems.count)
                            }
                            ForEach(recentItems) { item in
                                row(item)
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }
            .onChange(of: model.selectedID) { _, id in
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
        }
    }

    private func row(_ item: ClipItem) -> some View {
        ClipRowView(
            item: item,
            isSelected: model.selectedID == item.id,
            isHovered: hoveredID == item.id,
            onPaste: { onPaste(item, false) },
            onPastePlain: { onPaste(item, true) },
            onTogglePin: { model.togglePin(item) },
            onDelete: { model.delete(item) },
            onOpen: { open(item) },
            onHover: { hovering in
                if hovering {
                    hoveredID = item.id
                } else if hoveredID == item.id {
                    hoveredID = nil
                }
            }
        )
        .id(item.id)
    }

    private func sectionHeader(_ title: String, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
            Text("\(count)")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.tertiary)
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .padding(.bottom, 2)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: emptyStateIcon)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(.tertiary)
            Text(emptyStateTitle)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            Text(emptyStateSubtitle)
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 90)
    }

    private var emptyStateIcon: String {
        model.searchText.isEmpty ? "doc.on.clipboard" : "magnifyingglass"
    }

    private var emptyStateTitle: String {
        if !model.searchText.isEmpty { return "No matches" }
        if model.filter == .pinned { return "No pinned items" }
        if model.filter != .all { return "Nothing here yet" }
        if model.isPaused { return "History is paused" }
        return "Your clipboard is empty"
    }

    private var emptyStateSubtitle: String {
        if !model.searchText.isEmpty {
            return "Try a different search."
        }
        if model.filter == .pinned {
            return "Hover an item and click the pin to keep it forever."
        }
        if model.filter != .all {
            return "Copy something that matches this filter."
        }
        if model.isPaused {
            return "Resume history to start saving new copies."
        }
        return "Copy text, images, links, or files and they'll show up here."
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 10) {
            KeyHint(keys: "↑↓", label: "Navigate")
            KeyHint(keys: "↩", label: "Paste")
            KeyHint(keys: "⌘↩", label: "Plain")
            KeyHint(keys: "⌘⌫", label: "Delete")
            Spacer(minLength: 0)
            Text("\(model.store.items.count)")
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.tertiary)
                .help("Items in history")
            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Settings")
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
    }

    // MARK: - Helpers

    private func focusSearch() {
        DispatchQueue.main.async {
            searchFocused = true
        }
    }

    private func open(_ item: ClipItem) {
        onClose()
        switch item.kind {
        case .link:
            if let url = item.webURL {
                NSWorkspace.shared.open(url)
            }
        case .files:
            let urls = (item.fileURLStrings ?? []).map { URL(fileURLWithPath: $0) }
            if !urls.isEmpty {
                NSWorkspace.shared.activateFileViewerSelecting(urls)
            }
        default:
            break
        }
    }
}

// MARK: - Small components

struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(
                        isSelected
                            ? Color.accentColor.opacity(0.15)
                            : Color.primary.opacity(hovered ? 0.07 : 0.03)
                    )
                )
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

struct KeyHint: View {
    let keys: String
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Text(keys)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
        }
        .fixedSize()
    }
}
