import AppKit
import RuntimeRadarCore
import SwiftUI

@main
struct RuntimeRadarMenuApp: App {
    @StateObject private var model = RuntimeRadarMenuModel()

    var body: some Scene {
        MenuBarExtra {
            RuntimeRadarMenuView(model: model)
                .frame(width: 302)
        } label: {
            Label("Runtime Radar", systemImage: model.statusIcon)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class RuntimeRadarMenuModel: ObservableObject {
    @Published private(set) var snapshot: RuntimeSnapshot = .empty
    @Published private(set) var services: [Service] = []
    @Published private(set) var isRefreshing = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var projectOrder: [String]
    @Published private(set) var hiddenProjects: Set<String>

    private let makeDetector: () -> RuntimeDetector
    private let projectOrderStore: ProjectOrderStore
    private let hiddenProjectsStore: HiddenProjectsStore
    private let autoRefreshIntervalNanoseconds: UInt64
    private var autoRefreshTask: Task<Void, Never>?

    init(
        makeDetector: @escaping () -> RuntimeDetector = { RuntimeDetector.live(labels: .loadDefault()) },
        projectOrderStore: ProjectOrderStore = .default,
        hiddenProjectsStore: HiddenProjectsStore = .default,
        autoRefreshIntervalNanoseconds: UInt64 = 10_000_000_000
    ) {
        self.makeDetector = makeDetector
        self.projectOrderStore = projectOrderStore
        self.hiddenProjectsStore = hiddenProjectsStore
        self.autoRefreshIntervalNanoseconds = autoRefreshIntervalNanoseconds
        self.projectOrder = projectOrderStore.load()
        self.hiddenProjects = Set(hiddenProjectsStore.load())
        startAutoRefresh()
    }

    var liveCount: Int {
        services.filter { $0.status == .live }.count
    }

    var localCount: Int {
        services.filter { $0.status == .local }.count
    }

    var offlineCount: Int {
        services.filter { $0.status == .offline }.count
    }

    var statusIcon: String {
        services.isEmpty ? "dot.radiowaves.left.and.right" : "dot.radiowaves.left.and.right"
    }

    func refresh() async {
        guard !isRefreshing else { return }

        isRefreshing = true
        errorMessage = nil
        defer { isRefreshing = false }

        do {
            snapshot = try await makeDetector().detectSnapshot()
            services = snapshot.allServices
        } catch is CancellationError {
            errorMessage = "Refresh cancelled."
        } catch {
            errorMessage = String(describing: error)
        }
    }

    func orderedProjects(from projectNames: [String]) -> [String] {
        let available = Set(projectNames)
        var ordered: [String] = []

        for project in projectOrder where available.contains(project) {
            ordered.append(project)
        }

        let missing = projectNames
            .filter { !ordered.contains($0) }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        ordered.append(contentsOf: missing)
        return ordered
    }

    func canMoveProject(_ project: String, direction: ProjectMoveDirection, visibleProjects: [String]) -> Bool {
        guard let index = orderedProjects(from: visibleProjects).firstIndex(of: project) else {
            return false
        }

        switch direction {
        case .up:
            return index > 0
        case .down:
            return index < visibleProjects.count - 1
        }
    }

    func moveProject(_ project: String, direction: ProjectMoveDirection, visibleProjects: [String]) {
        var ordered = orderedProjects(from: visibleProjects)
        guard let index = ordered.firstIndex(of: project) else { return }

        let targetIndex: Int
        switch direction {
        case .up:
            targetIndex = index - 1
        case .down:
            targetIndex = index + 1
        }

        guard ordered.indices.contains(targetIndex) else { return }
        ordered.swapAt(index, targetIndex)

        let visible = Set(visibleProjects)
        let hiddenSavedProjects = projectOrder.filter { !visible.contains($0) }
        saveProjectOrder(ordered + hiddenSavedProjects)
    }

    func resetProjectOrder() {
        saveProjectOrder([])
    }

    func isProjectHidden(_ project: String) -> Bool {
        hiddenProjects.contains(project)
    }

    func hideProject(_ project: String) {
        var next = hiddenProjects
        next.insert(project)
        saveHiddenProjects(next)
    }

    func unhideProject(_ project: String) {
        var next = hiddenProjects
        next.remove(project)
        saveHiddenProjects(next)
    }

    @discardableResult
    func saveLabel(for service: Service, project: String, name: String) async -> Bool {
        let trimmedProject = project.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            errorMessage = "Name cannot be empty."
            return false
        }

        do {
            let label = ServiceLabel(
                project: trimmedProject.isEmpty ? nil : trimmedProject,
                name: trimmedName,
                kind: service.kind
            )
            try LabelStore.loadDefault()
                .setting(label, for: service.host, port: service.port)
                .saveDefault()
            applyLabel(label, to: service)
            Task { [weak self] in
                await self?.refresh()
            }
            return true
        } catch {
            errorMessage = "Could not save label: \(error)"
            return false
        }
    }

    @discardableResult
    func releaseLabel(for service: Service) async -> Bool {
        do {
            try LabelStore.loadDefault()
                .removingLabel(for: service.host, port: service.port)
                .saveDefault()
            await refresh()
            return true
        } catch {
            errorMessage = "Could not release port: \(error)"
            return false
        }
    }

    private func applyLabel(_ label: ServiceLabel, to service: Service) {
        services = services.map { updatedService($0, matching: service, label: label) }

        snapshot.projects = snapshot.projects.map { project in
            var next = project
            next.services = project.services.map { updatedService($0, matching: service, label: label) }
            return next
        }
        snapshot.tools = snapshot.tools.map { updatedService($0, matching: service, label: label) }
        snapshot.system = snapshot.system.map { updatedService($0, matching: service, label: label) }
    }

    private func updatedService(_ current: Service, matching service: Service, label: ServiceLabel) -> Service {
        guard current.id == service.id else { return current }

        var next = current
        next.project = label.project
        next.name = label.name
        next.kind = label.kind
        next.confidence = .labeled
        if !next.source.contains(.labelStore) {
            next.source.append(.labelStore)
        }
        return next
    }

    private func saveProjectOrder(_ order: [String]) {
        let deduped = order.reduce(into: [String]()) { result, project in
            guard !project.isEmpty, !result.contains(project) else { return }
            result.append(project)
        }

        do {
            try projectOrderStore.save(deduped)
            projectOrder = deduped
        } catch {
            errorMessage = "Could not save project order: \(error)"
        }
    }

    private func saveHiddenProjects(_ projects: Set<String>) {
        let sortedProjects = projects.sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }

        do {
            try hiddenProjectsStore.save(sortedProjects)
            hiddenProjects = Set(sortedProjects)
        } catch {
            errorMessage = "Could not save hidden projects: \(error)"
        }
    }

    private func startAutoRefresh() {
        guard autoRefreshTask == nil else { return }

        let interval = autoRefreshIntervalNanoseconds
        autoRefreshTask = Task { [weak self] in
            await self?.refresh()

            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: interval)
                } catch {
                    break
                }

                await self?.refresh()
            }
        }
    }
}

enum ProjectMoveDirection {
    case up
    case down
}

struct ProjectOrderStore {
    let url: URL?

    static var `default`: ProjectOrderStore {
        ProjectOrderStore(url: defaultURL())
    }

    func load() -> [String] {
        guard let url,
              let data = try? Data(contentsOf: url),
              let projects = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return projects
    }

    func save(_ projects: [String]) throws {
        guard let url else { return }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(projects)
        try data.write(to: url, options: [.atomic])
    }

    private static func defaultURL() -> URL? {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("Runtime Radar/project-order.json")
    }
}

struct HiddenProjectsStore {
    let url: URL?

    static var `default`: HiddenProjectsStore {
        HiddenProjectsStore(url: defaultURL())
    }

    func load() -> [String] {
        guard let url,
              let data = try? Data(contentsOf: url),
              let projects = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return projects
    }

    func save(_ projects: [String]) throws {
        guard let url else { return }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(projects)
        try data.write(to: url, options: [.atomic])
    }

    private static func defaultURL() -> URL? {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("Runtime Radar/hidden-projects.json")
    }
}

struct RuntimeRadarMenuView: View {
    @ObservedObject var model: RuntimeRadarMenuModel
    @State private var selectedFilter: ServiceFilter = .dev
    @State private var collapsedGroups = Set<String>()
    @State private var collapsedPortGroups = Set<String>()
    @State private var collapsedTmuxGroups = Set<String>()
    @State private var isReorderingProjects = false
    @State private var serviceListContentHeight: CGFloat = 0

    private let maxServiceListHeight: CGFloat = 600

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            filterBar

            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }

            if visibleItemCount == 0 && !model.isRefreshing {
                VStack(spacing: 7) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text(emptyTitle)
                        .font(.subheadline.weight(.semibold))
                    Text(emptyMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 180)
            } else {
                serviceList
            }
        }
        .padding(12)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Runtime Radar")
                    .font(.headline)
                    .lineLimit(1)
                Text(headerSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if model.isRefreshing {
                ProgressView()
                    .controlSize(.small)
            }

            Button {
                isReorderingProjects.toggle()
            } label: {
                Image(systemName: isReorderingProjects ? "checkmark" : "arrow.up.arrow.down")
            }
            .buttonStyle(.borderless)
            .help(isReorderingProjects ? "Done ordering projects" : "Reorder projects")

            Button {
                toggleAllGroups()
            } label: {
                Image(systemName: allGroupsCollapsed ? "rectangle.expand.vertical" : "rectangle.compress.vertical")
            }
            .buttonStyle(.borderless)
            .help(allGroupsCollapsed ? "Expand categories" : "Fold categories")

            Button {
                Task { await model.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("Refresh services")
        }
    }

    private var headerSummary: String {
        let services = visibleServices
        var parts = [
            "\(services.count) ports",
            "\(services.filter { $0.status == .live }.count) live",
            "\(services.filter { $0.status == .local }.count) local"
        ]
        let offlineCount = services.filter { $0.status == .offline }.count
        if offlineCount > 0 {
            parts.append("\(offlineCount) off")
        }
        return parts.joined(separator: " · ")
    }

    private var filterBar: some View {
        Picker("Filter", selection: $selectedFilter) {
            ForEach(ServiceFilter.visibleFilters) { filter in
                Text(filter.title).tag(filter)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
    }

    private var serviceList: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(runtimeGroups) { group in
                    ServiceGroupView(
                        project: group.name,
                        runtime: group.projectRuntime,
                        services: group.services,
                        workers: group.workers,
                        isExpanded: groupExpansionBinding(for: group.name),
                        isPortsExpanded: portExpansionBinding(for: group.name),
                        isTmuxExpanded: tmuxExpansionBinding(for: group.name),
                        isReordering: isReorderingProjects && group.projectRuntime != nil,
                        isHidden: group.isHidden,
                        canMoveUp: model.canMoveProject(group.name, direction: .up, visibleProjects: movableProjectNames),
                        canMoveDown: model.canMoveProject(group.name, direction: .down, visibleProjects: movableProjectNames),
                        moveUp: {
                            model.moveProject(group.name, direction: .up, visibleProjects: movableProjectNames)
                        },
                        moveDown: {
                            model.moveProject(group.name, direction: .down, visibleProjects: movableProjectNames)
                        },
                        hide: {
                            model.hideProject(group.name)
                        },
                        unhide: {
                            model.unhideProject(group.name)
                        },
                        saveLabel: { service, project, name in
                        await model.saveLabel(for: service, project: project, name: name)
                        },
                        releaseLabel: { service in
                            await model.releaseLabel(for: service)
                        }
                    )
                }
            }
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: ServiceListHeightPreferenceKey.self,
                        value: proxy.size.height
                    )
                }
            )
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(height: serviceListHeight)
        .onPreferenceChange(ServiceListHeightPreferenceKey.self) { height in
            serviceListContentHeight = height
        }
    }

    private var serviceListHeight: CGFloat {
        let measuredHeight = serviceListContentHeight > 0 ? serviceListContentHeight : maxServiceListHeight
        return min(measuredHeight, maxServiceListHeight)
    }

    private var visibleItemCount: Int {
        runtimeGroups.reduce(0) { $0 + $1.services.count + $1.workers.count }
    }

    private var visibleServices: [Service] {
        runtimeGroups.flatMap(\.services)
    }

    private var runtimeGroups: [RuntimeGroup] {
        var projectGroups: [RuntimeGroup] = []

        for project in model.snapshot.projects {
            let services = project.services.filter {
                selectedFilter.includes($0)
            }
            let includeWorkers = selectedFilter.includesWorkers
            guard !services.isEmpty || (includeWorkers && !project.workers.isEmpty) else { continue }
            let isHidden = model.isProjectHidden(project.name)
            guard !isHidden || isReorderingProjects else { continue }
            projectGroups.append(RuntimeGroup(
                name: project.name,
                services: services,
                workers: includeWorkers ? project.workers : [],
                projectRuntime: project,
                isHidden: isHidden
            ))
        }

        var groups = orderedProjectGroups(projectGroups)

        let tools = model.snapshot.tools.filter {
            selectedFilter.includes($0)
        }
        if !tools.isEmpty {
            groups.append(RuntimeGroup(name: "Tools", services: tools, workers: [], projectRuntime: nil, isHidden: false))
        }

        let system = model.snapshot.system.filter {
            selectedFilter.includes($0)
        }
        if !system.isEmpty {
            groups.append(RuntimeGroup(name: "System", services: system, workers: [], projectRuntime: nil, isHidden: false))
        }

        return groups
    }

    private var movableProjectNames: [String] {
        runtimeGroups
            .filter { $0.projectRuntime != nil }
            .filter { !$0.isHidden }
            .map(\.name)
    }

    private func orderedProjectGroups(_ groups: [RuntimeGroup]) -> [RuntimeGroup] {
        let orderedNames = model.orderedProjects(from: groups.map(\.name))
        let order = Dictionary(uniqueKeysWithValues: orderedNames.enumerated().map { ($1, $0) })
        return groups.sorted { lhs, rhs in
            let lhsIndex = order[lhs.name] ?? Int.max
            let rhsIndex = order[rhs.name] ?? Int.max
            if lhsIndex != rhsIndex { return lhsIndex < rhsIndex }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private var visibleGroupNames: Set<String> {
        Set(runtimeGroups.map(\.name))
    }

    private var allGroupsCollapsed: Bool {
        !runtimeGroups.isEmpty && visibleGroupNames.isSubset(of: collapsedGroups)
    }

    private func toggleAllGroups() {
        if allGroupsCollapsed {
            collapsedGroups.subtract(visibleGroupNames)
        } else {
            collapsedGroups.formUnion(visibleGroupNames)
        }
    }

    private func groupExpansionBinding(for project: String) -> Binding<Bool> {
        Binding(
            get: { !collapsedGroups.contains(project) },
            set: { isExpanded in
                if isExpanded {
                    collapsedGroups.remove(project)
                } else {
                    collapsedGroups.insert(project)
                }
            }
        )
    }

    private func portExpansionBinding(for project: String) -> Binding<Bool> {
        Binding(
            get: { !collapsedPortGroups.contains(project) },
            set: { isExpanded in
                if isExpanded {
                    collapsedPortGroups.remove(project)
                } else {
                    collapsedPortGroups.insert(project)
                }
            }
        )
    }

    private func tmuxExpansionBinding(for project: String) -> Binding<Bool> {
        Binding(
            get: { !collapsedTmuxGroups.contains(project) },
            set: { isExpanded in
                if isExpanded {
                    collapsedTmuxGroups.remove(project)
                } else {
                    collapsedTmuxGroups.insert(project)
                }
            }
        )
    }

    private var emptyTitle: String {
        model.services.isEmpty ? "No Services" : "No \(selectedFilter.emptyTitle) Ports"
    }

    private var emptyMessage: String {
        model.services.isEmpty
            ? "No listening local services detected."
            : "Nothing matches the current filter."
    }
}

private struct ServiceListHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct RuntimeGroup: Identifiable {
    var id: String { name }
    let name: String
    let services: [Service]
    let workers: [RuntimeWorker]
    let projectRuntime: ProjectRuntime?
    let isHidden: Bool
}

struct ServiceGroupView: View {
    let project: String
    let runtime: ProjectRuntime?
    let services: [Service]
    let workers: [RuntimeWorker]
    @Binding var isExpanded: Bool
    @Binding var isPortsExpanded: Bool
    @Binding var isTmuxExpanded: Bool
    let isReordering: Bool
    let isHidden: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
    let moveUp: () -> Void
    let moveDown: () -> Void
    let hide: () -> Void
    let unhide: () -> Void
    let saveLabel: (Service, String, String) async -> Bool
    let releaseLabel: (Service) async -> Bool

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 6) {
                if !services.isEmpty {
                    DisclosureGroup(isExpanded: $isPortsExpanded) {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(services) { service in
                                ServiceRowView(service: service) { project, name in
                                    await saveLabel(service, project, name)
                                } releaseLabel: {
                                    await releaseLabel(service)
                                }
                            }
                        }
                        .padding(.top, 2)
                    } label: {
                        HStack(spacing: 6) {
                            Text("Ports")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)
                            Spacer()
                            summaryText(portSummaryParts)
                        }
                    }
                    .disclosureGroupStyle(.automatic)
                }

                if !workers.isEmpty {
                    DisclosureGroup(isExpanded: $isTmuxExpanded) {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(workers) { worker in
                                WorkerRowView(worker: worker)
                            }
                        }
                        .padding(.top, 2)
                    } label: {
                        HStack(spacing: 6) {
                            Text("tmux")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)
                            Spacer()
                            Text("\(workers.count)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disclosureGroupStyle(.automatic)
                }
            }
            .padding(.top, 5)
            .padding(.leading, 10)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(Color.secondary.opacity(0.16))
                    .frame(width: 1)
                    .padding(.vertical, 3)
            }
        } label: {
            HStack(spacing: 6) {
                Text(project)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .lineLimit(1)

                if isReordering {
                    HStack(spacing: 3) {
                        Button {
                            moveUp()
                        } label: {
                            Image(systemName: "chevron.up")
                        }
                        .disabled(!canMoveUp)
                        .help("Move project up")

                        Button {
                            moveDown()
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .disabled(!canMoveDown)
                        .help("Move project down")

                        Button {
                            isHidden ? unhide() : hide()
                        } label: {
                            Image(systemName: isHidden ? "eye" : "eye.slash")
                        }
                        .help(isHidden ? "Show project" : "Hide project")
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.mini)
                }

                Spacer()

                summaryText(groupSummaryParts)
            }
        }
        .disclosureGroupStyle(.automatic)
        .opacity(isHidden ? 0.58 : 1)
    }

    @ViewBuilder
    private func summaryText(_ parts: [SummaryPart]) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                if index > 0 {
                    Text("·")
                        .foregroundStyle(.secondary)
                }
                Text(part.text)
                    .foregroundStyle(part.color)
            }
        }
        .font(.caption2.monospacedDigit())
        .lineLimit(1)
    }

    private var groupSummaryParts: [SummaryPart] {
        if isHidden {
            return [.init("hidden", color: .secondary)]
        }

        var parts: [SummaryPart] = []
        if let gitState = runtime?.gitState, gitState.status != .clean {
            parts.append(.init(gitState.status.rawValue, color: .orange))
        }

        let liveCount = services.filter { $0.status == .live }.count
        let localCount = services.filter { $0.status == .local }.count
        let offlineCount = services.filter { $0.status == .offline }.count
        if liveCount > 0 { parts.append(.init("\(liveCount) live", color: .secondary)) }
        if localCount > 0 { parts.append(.init("\(localCount) local", color: .secondary)) }
        if offlineCount > 0 { parts.append(.init("\(offlineCount) off", color: .red)) }
        if !workers.isEmpty { parts.append(.init("\(workers.count) tmux", color: .secondary)) }

        if parts.isEmpty {
            parts.append(.init("\(services.count) ports", color: .secondary))
        }

        return parts
    }

    private var portSummaryParts: [SummaryPart] {
        var parts: [SummaryPart] = []
        let liveCount = services.filter { $0.status == .live }.count
        let localCount = services.filter { $0.status == .local }.count
        let offlineCount = services.filter { $0.status == .offline }.count
        if liveCount > 0 { parts.append(.init("\(liveCount) live", color: .secondary)) }
        if localCount > 0 { parts.append(.init("\(localCount) local", color: .secondary)) }
        if offlineCount > 0 { parts.append(.init("\(offlineCount) off", color: .red)) }
        return parts.isEmpty ? [.init("\(services.count)", color: .secondary)] : parts
    }
}

private struct SummaryPart {
    let text: String
    let color: Color

    init(_ text: String, color: Color) {
        self.text = text
        self.color = color
    }
}

private struct WorkerRowView: View {
    let worker: RuntimeWorker

    private var display: TmuxRoleDisplay {
        TmuxRoleDisplay(session: worker.session, project: worker.project, subsystem: worker.subsystem)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Circle()
                .fill(worker.attached ? Color.cyan : Color.secondary)
                .frame(width: 5, height: 5)

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(display.roleName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Spacer()
                    Text("\(worker.pid)")
                        .font(.caption.monospacedDigit().weight(.semibold))
                }

                HStack(spacing: 6) {
                    Text(workerSubtitle)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 3)
        .padding(.horizontal, 2)
    }

    private var workerSubtitle: String {
        [
            worker.project?.lowercased(),
            worker.kind.rawValue,
            worker.attached ? "attached" : "detached",
            worker.currentCommand?.lowercased()
        ]
        .compactMap { value in
            guard let value, !value.isEmpty else { return nil }
            return value
        }
        .joined(separator: " · ")
    }
}

struct ServiceRowView: View {
    let service: Service
    let saveLabel: (String, String) async -> Bool
    let releaseLabel: () async -> Bool

    @State private var projectText: String
    @State private var nameText: String
    @State private var displayName: String
    @State private var saveState: LabelSaveState = .idle
    @State private var releaseState: LabelReleaseState = .idle
    @State private var savedPulse = false

    init(
        service: Service,
        saveLabel: @escaping (String, String) async -> Bool,
        releaseLabel: @escaping () async -> Bool
    ) {
        self.service = service
        self.saveLabel = saveLabel
        self.releaseLabel = releaseLabel
        _projectText = State(initialValue: service.project ?? "")
        _nameText = State(initialValue: service.name)
        _displayName = State(initialValue: service.name)
    }

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                labelEditor
                if let tmux = service.tmux {
                    detailLine(
                        "Tmux",
                        "\(tmux.session)/\(tmux.window) \(tmux.pane) · \(tmux.attached ? "attached" : "detached")"
                    )
                }
                detailLine("Process", service.processName ?? "Unknown")
                detailLine("PID", service.pid.map(String.init) ?? "Unknown")
                detailLine("Source", service.source.map(\.rawValue).joined(separator: ", "))

                HStack {
                    if let url = service.url, let target = URL(string: url) {
                        Button("Open") {
                            NSWorkspace.shared.open(target)
                        }
                    }

                    Button("Copy Address") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString("\(service.host):\(service.port)", forType: .string)
                    }

                    if let url = service.url {
                        Button("Copy URL") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(url, forType: .string)
                        }
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                if canReleaseLabel {
                    Button {
                        Task { await releaseCurrentLabel() }
                    } label: {
                        HStack(spacing: 5) {
                            if releaseState == .releasing {
                                ProgressView()
                                    .controlSize(.mini)
                            } else if releaseState == .released {
                                Image(systemName: "checkmark")
                            } else if releaseState == .failed {
                                Image(systemName: "exclamationmark.triangle")
                            }
                            Text(releaseState.title)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(releaseState == .releasing)
                    .help("Forget this saved label or expected offline port.")
                }
            }
            .padding(.top, 6)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 6, height: 6)

                    Text(displayName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    Text("\(service.port)")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.primary)
                }

                HStack(spacing: 6) {
                    Text(service.host)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text(service.status.rawValue)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(statusColor)

                    if let rowMetadata {
                        Text(rowMetadata)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .background(rowBackground)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(savedPulse ? Color.accentColor.opacity(0.75) : Color.clear, lineWidth: 1)
        }
        .animation(.easeInOut(duration: 0.16), value: savedPulse)
        .onChange(of: service.name) { newName in
            guard saveState != .saving else { return }
            displayName = newName
            nameText = newName
        }
        .onChange(of: service.project) { newProject in
            guard saveState != .saving else { return }
            projectText = newProject ?? ""
        }
    }

    private var rowBackground: Color {
        if savedPulse {
            return Color.accentColor.opacity(0.16)
        }
        return Color(nsColor: .controlBackgroundColor).opacity(0.38)
    }

    private var statusColor: Color {
        switch service.status {
        case .live:
            return .green
        case .local:
            return .orange
        case .offline:
            return .red
        }
    }

    private var rowMetadata: String? {
        if let tmux = service.tmux {
            let display = TmuxRoleDisplay(
                session: tmux.session,
                project: service.project,
                subsystem: service.subsystem
            )
            return "\(display.roleName) · \(tmux.attached ? "attached" : "detached")"
        }
        if service.status == .offline {
            return "expected"
        }
        if service.kind == .unknown {
            return nil
        }
        return service.kind.rawValue
    }

    private var canReleaseLabel: Bool {
        service.source.contains(.labelStore)
    }

    private var labelEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Label")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            TextField("Name", text: $nameText)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)

            TextField("Project", text: $projectText)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)

            if let tmux = service.tmux {
                HStack(spacing: 6) {
                    Button("Use Session") {
                        projectText = tmux.session
                    }

                    Button("Use Window") {
                        nameText = tmux.window
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            HStack {
                Button {
                    Task { await saveCurrentLabel() }
                } label: {
                    HStack(spacing: 5) {
                        if saveState == .saving {
                            ProgressView()
                                .controlSize(.mini)
                        } else if saveState == .saved {
                            Image(systemName: "checkmark")
                        } else if saveState == .failed {
                            Image(systemName: "exclamationmark.triangle")
                        }
                        Text(saveState.title)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(saveState == .saving || nameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Spacer()
            }
        }
    }

    @MainActor
    private func saveCurrentLabel() async {
        guard saveState != .saving else { return }

        let nextName = nameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nextName.isEmpty else { return }

        saveState = .saving
        savedPulse = false

        let didSave = await saveLabel(projectText, nextName)
        if didSave {
            displayName = nextName
            withAnimation(.easeInOut(duration: 0.16)) {
                saveState = .saved
                savedPulse = true
            }
            try? await Task.sleep(nanoseconds: 1_100_000_000)
            withAnimation(.easeInOut(duration: 0.16)) {
                saveState = .idle
                savedPulse = false
            }
        } else {
            withAnimation(.easeInOut(duration: 0.16)) {
                saveState = .failed
            }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            withAnimation(.easeInOut(duration: 0.16)) {
                saveState = .idle
            }
        }
    }

    @MainActor
    private func releaseCurrentLabel() async {
        guard releaseState != .releasing else { return }

        releaseState = .releasing
        let didRelease = await releaseLabel()
        if didRelease {
            withAnimation(.easeInOut(duration: 0.16)) {
                releaseState = .released
            }
        } else {
            withAnimation(.easeInOut(duration: 0.16)) {
                releaseState = .failed
            }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            withAnimation(.easeInOut(duration: 0.16)) {
                releaseState = .idle
            }
        }
    }

    private func detailLine(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .foregroundStyle(.secondary)
                .frame(width: 54, alignment: .leading)
            Text(value)
                .textSelection(.enabled)
                .lineLimit(2)
        }
        .font(.caption)
    }
}

private struct TmuxRoleDisplay {
    let session: String
    let project: String?
    let subsystem: String?

    var roleName: String {
        let source = normalizedRoleSource
        if source.contains("tunnel") { return "tunnel" }
        if source.contains("back") { return "backend" }
        if source.contains("front") { return "frontend" }
        if let subsystem, !subsystem.isEmpty { return subsystem }
        return source.replacingOccurrences(of: "-", with: " ")
    }

    private var normalizedRoleSource: String {
        var value = session.lowercased()
        for prefix in ["codex-", "claude-", "gemini-"] where value.hasPrefix(prefix) {
            value.removeFirst(prefix.count)
        }
        if let project = project?.lowercased(), value.hasPrefix("\(project)-") {
            value.removeFirst(project.count + 1)
        }
        return value
    }
}

private enum LabelSaveState: Equatable {
    case idle
    case saving
    case saved
    case failed

    var title: String {
        switch self {
        case .idle:
            return "Save Label"
        case .saving:
            return "Saving..."
        case .saved:
            return "Saved"
        case .failed:
            return "Failed"
        }
    }
}

private enum LabelReleaseState: Equatable {
    case idle
    case releasing
    case released
    case failed

    var title: String {
        switch self {
        case .idle:
            return "Release"
        case .releasing:
            return "Releasing..."
        case .released:
            return "Released"
        case .failed:
            return "Failed"
        }
    }
}

private enum ServiceFilter: String, CaseIterable, Identifiable {
    case dev
    case all
    case system

    static let visibleFilters: [ServiceFilter] = [.dev, .all, .system]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dev: return "Dev"
        case .all: return "All"
        case .system: return "System"
        }
    }

    var emptyTitle: String {
        title
    }

    var includesWorkers: Bool {
        switch self {
        case .dev, .all:
            return true
        case .system:
            return false
        }
    }

    func includes(_ service: Service) -> Bool {
        switch self {
        case .dev:
            return service.visibility != .system
        case .all:
            return true
        case .system:
            return service.visibility == .system
        }
    }
}
