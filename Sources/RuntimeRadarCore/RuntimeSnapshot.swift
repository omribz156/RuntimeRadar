import Foundation

public struct ProjectRuntime: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var rootPath: String?
    public var gitState: GitState?
    public var services: [Service]
    public var workers: [RuntimeWorker]

    public init(
        id: String,
        name: String,
        rootPath: String?,
        gitState: GitState?,
        services: [Service],
        workers: [RuntimeWorker]
    ) {
        self.id = id
        self.name = name
        self.rootPath = rootPath
        self.gitState = gitState
        self.services = services
        self.workers = workers
    }

    public var liveCount: Int {
        services.filter { $0.status == .live }.count
    }

    public var localCount: Int {
        services.filter { $0.status == .local }.count
    }
}

public struct RuntimeSnapshot: Codable, Equatable, Sendable {
    public var projects: [ProjectRuntime]
    public var tools: [Service]
    public var system: [Service]
    public var workers: [RuntimeWorker]

    public init(projects: [ProjectRuntime], tools: [Service], system: [Service], workers: [RuntimeWorker]) {
        self.projects = projects
        self.tools = tools
        self.system = system
        self.workers = workers
    }

    public var allServices: [Service] {
        projects.flatMap(\.services) + tools + system
    }

    public static let empty = RuntimeSnapshot(projects: [], tools: [], system: [], workers: [])

    public static func build(
        from services: [Service],
        workers: [RuntimeWorker] = [],
        gitStateScanner: GitStateScanning = NoopGitStateScanner()
    ) -> RuntimeSnapshot {
        let projectServices = services.filter { $0.visibility == .project }
        let grouped = Dictionary(grouping: projectServices) { service in
            service.project ?? "Unassigned"
        }
        let workersByProject = Dictionary(grouping: workers.filter { $0.project != nil }) { worker in
            worker.project ?? "Unassigned"
        }
        let projectNames = Set(grouped.keys).union(workersByProject.keys)

        let projects: [ProjectRuntime] = projectNames
            .map { project in
                let services = grouped[project] ?? []
                let workers = workersByProject[project] ?? []
                let rootPath = services.first(where: { $0.projectRoot != nil })?.projectRoot
                    ?? workers.first(where: { $0.projectRoot != nil })?.projectRoot
                return ProjectRuntime(
                    id: rootPath ?? project,
                    name: project,
                    rootPath: rootPath,
                    gitState: gitStateScanner.gitState(for: rootPath),
                    services: services.sortedByRuntimeOrder(),
                    workers: workers
                )
            }
            .sorted(by: { lhs, rhs in
                lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            })

        return RuntimeSnapshot(
            projects: projects,
            tools: services.filter { $0.visibility == .tool }.sortedByRuntimeOrder(),
            system: services.filter { $0.visibility == .system }.sortedByRuntimeOrder(),
            workers: workers.filter { $0.project == nil }
        )
    }
}

private extension Array where Element == Service {
    func sortedByRuntimeOrder() -> [Service] {
        sorted { lhs, rhs in
            if lhs.port != rhs.port { return lhs.port < rhs.port }
            if lhs.host != rhs.host { return lhs.host < rhs.host }

            let lhsPid = lhs.pid ?? Int.max
            let rhsPid = rhs.pid ?? Int.max
            if lhsPid != rhsPid { return lhsPid < rhsPid }

            return lhs.name < rhs.name
        }
    }
}
