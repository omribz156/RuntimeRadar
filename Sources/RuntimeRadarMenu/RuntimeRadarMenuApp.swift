import AppKit
import RuntimeRadarCore
import SwiftUI

@main
struct RuntimeRadarMenuApp: App {
    @StateObject private var model = RuntimeRadarMenuModel()

    var body: some Scene {
        MenuBarExtra {
            RuntimeRadarMenuView(model: model)
                .frame(width: 310)
                .task {
                    await model.refresh()
                }
        } label: {
            Label("Runtime Radar", systemImage: model.statusIcon)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class RuntimeRadarMenuModel: ObservableObject {
    @Published private(set) var services: [Service] = []
    @Published private(set) var isRefreshing = false
    @Published private(set) var errorMessage: String?

    private let detector: RuntimeDetector

    init(detector: RuntimeDetector = RuntimeDetector()) {
        self.detector = detector
    }

    var liveCount: Int {
        services.filter { $0.status == .live }.count
    }

    var localCount: Int {
        services.filter { $0.status == .local }.count
    }

    var statusIcon: String {
        services.isEmpty ? "dot.radiowaves.left.and.right" : "dot.radiowaves.left.and.right"
    }

    var groupedServices: [(project: String, services: [Service])] {
        let grouped = Dictionary(grouping: services) { service in
            service.project ?? "Unassigned"
        }

        return grouped
            .map { (project: $0.key, services: $0.value) }
            .sorted { lhs, rhs in
                if lhs.project == "Unassigned" { return false }
                if rhs.project == "Unassigned" { return true }
                return lhs.project.localizedCaseInsensitiveCompare(rhs.project) == .orderedAscending
            }
    }

    func refresh() async {
        isRefreshing = true
        errorMessage = nil
        defer { isRefreshing = false }

        do {
            services = try await detector.detect()
        } catch is CancellationError {
            errorMessage = "Refresh cancelled."
        } catch {
            errorMessage = String(describing: error)
        }
    }
}

struct RuntimeRadarMenuView: View {
    @ObservedObject var model: RuntimeRadarMenuModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header

            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }

            if model.services.isEmpty && !model.isRefreshing {
                VStack(spacing: 8) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("No Services")
                        .font(.headline)
                    Text("No listening local services detected.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 160)
            } else {
                serviceList
            }
        }
        .padding(12)
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Runtime Radar")
                    .font(.headline)
                Text("\(model.liveCount) live · \(model.localCount) local")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if model.isRefreshing {
                ProgressView()
                    .controlSize(.small)
            }

            Button {
                Task { await model.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("Refresh services")
        }
    }

    private var serviceList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(model.groupedServices, id: \.project) { group in
                    ServiceGroupView(project: group.project, services: group.services)
                }
            }
        }
        .frame(maxHeight: 620)
    }
}

struct ServiceGroupView: View {
    let project: String
    let services: [Service]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(project)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                Spacer()

                Text("\(services.count)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 5) {
                ForEach(services) { service in
                    ServiceRowView(service: service)
                }
            }
        }
    }
}

struct ServiceRowView: View {
    let service: Service

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                detailLine("Process", service.processName ?? "Unknown")
                detailLine("PID", service.pid.map(String.init) ?? "Unknown")
                detailLine("Source", service.source.map(\.rawValue).joined(separator: ", "))

                HStack {
                    if let url = service.url, let target = URL(string: url) {
                        Button("Open") {
                            NSWorkspace.shared.open(target)
                        }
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
            }
            .padding(.top, 6)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 7, height: 7)

                    Text(service.name)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    Text(service.status.rawValue)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(statusColor)
                }

                HStack(spacing: 6) {
                    Text("\(service.host):\(service.port)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    Text(service.kind.rawValue)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 8)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private var statusColor: Color {
        service.status == .live ? .green : .orange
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
