import Foundation

public struct RuntimeDetector: Sendable {
    private let scanner: PortScanning
    private let prober: HTTPProber
    private let labels: LabelStore
    private let tmuxInspector: TmuxInspecting
    private let processTreeScanner: ProcessTreeScanning

    public static func live(labels: LabelStore = .loadDefault()) -> RuntimeDetector {
        RuntimeDetector(
            scanner: PortScanner(),
            prober: HTTPProber(),
            labels: labels,
            tmuxInspector: TmuxInspector(),
            processTreeScanner: ProcessTreeScanner()
        )
    }

    public init(
        scanner: PortScanning = PortScanner(),
        prober: HTTPProber = HTTPProber(),
        labels: LabelStore = .loadDefault(),
        tmuxInspector: TmuxInspecting = NoopTmuxInspector(),
        processTreeScanner: ProcessTreeScanning = EmptyProcessTreeScanner()
    ) {
        self.scanner = scanner
        self.prober = prober
        self.labels = labels
        self.tmuxInspector = tmuxInspector
        self.processTreeScanner = processTreeScanner
    }

    public func detect() async throws -> [Service] {
        let scannedPorts = try scanner.scan()
        let tmuxContext = scanTmuxContext()
        var seenPorts = Set<ListeningPortIdentity>()
        var uniquePorts: [ListeningPort] = []

        for port in scannedPorts {
            let identity = ListeningPortIdentity(port: port)
            guard seenPorts.insert(identity).inserted else { continue }
            uniquePorts.append(port)
        }

        var services: [Service] = []

        for port in uniquePorts {
            let label = labels.label(for: port.host, port: port.port)
            let probe = try await prober.probe(host: port.host, port: port.port)
            let kind = label?.kind ?? (probe.status == .live ? .web : inferKind(processName: port.processName, port: port.port))
            let name = label?.name ?? inferName(processName: port.processName, port: port.port)
            var sources: [ServiceSource] = [.portScan, .process]
            let tmux = tmuxContext.tmux(for: port.pid)
            if probe.status == .live { sources.append(.httpProbe) }
            if label != nil { sources.append(.labelStore) }
            if tmux != nil { sources.append(.tmux) }

            services.append(Service(
                id: "\(port.host):\(port.port)",
                project: label?.project,
                name: name,
                host: port.host,
                port: port.port,
                url: probe.url,
                kind: kind,
                status: probe.status,
                pid: port.pid,
                processName: port.processName,
                command: nil,
                source: sources,
                confidence: label == nil ? .inferred : .labeled,
                tmux: tmux
            ))
        }

        return services.sorted { lhs, rhs in
            if lhs.port != rhs.port { return lhs.port < rhs.port }
            if lhs.host != rhs.host { return lhs.host < rhs.host }

            let lhsPid = lhs.pid ?? Int.max
            let rhsPid = rhs.pid ?? Int.max
            if lhsPid != rhsPid { return lhsPid < rhsPid }

            return lhs.name < rhs.name
        }
    }

    private struct TmuxContext {
        let panes: [TmuxPane]
        let processTree: ProcessTree

        static let empty = TmuxContext(panes: [], processTree: ProcessTree(parentByPID: [:]))

        func tmux(for pid: Int) -> ServiceTmux? {
            guard let pane = panes.first(where: { pane in
                pane.panePID == pid || processTree.hasAncestor(pane.panePID, of: pid)
            }) else {
                return nil
            }

            return ServiceTmux(
                session: pane.session,
                window: pane.window,
                pane: pane.pane,
                attached: pane.attached,
                currentPath: pane.currentPath,
                currentCommand: pane.currentCommand
            )
        }
    }

    private func scanTmuxContext() -> TmuxContext {
        do {
            let panes = try tmuxInspector.scan()
            guard !panes.isEmpty else { return .empty }
            let tree = try processTreeScanner.scan()
            return TmuxContext(panes: panes, processTree: tree)
        } catch {
            return .empty
        }
    }

    private struct ListeningPortIdentity: Hashable {
        let host: String
        let port: Int
        let pid: Int
        let processName: String

        init(port: ListeningPort) {
            self.host = port.host
            self.port = port.port
            self.pid = port.pid
            self.processName = port.processName
        }
    }

    private func inferKind(processName: String, port: Int) -> ServiceKind {
        let lowered = processName.lowercased()
        if lowered.contains("postgres") || port == 5432 || port == 55432 {
            return .database
        }
        return .unknown
    }

    private func inferName(processName: String, port: Int) -> String {
        let lowered = processName.lowercased()
        if lowered.contains("postgres") { return "postgres" }
        if lowered.contains("node") { return "node" }
        return "\(processName):\(port)"
    }
}
