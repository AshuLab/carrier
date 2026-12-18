import Foundation
import Observation

/// Which picture a project's icon draws: the project it belongs to and the name its entry gives the image, which the host made (a UUID, so a new picture is a new name and an old one is never drawn again).
public struct ProjectIconImageRef: Hashable, Sendable {
    public let path: String
    public let name: String

    public init(path: String, name: String) {
        self.path = path
        self.name = name
    }
}

/// The pictures of the projects' icons of one host: asked of it with `getProjectIconImage` the first time a tile draws one, and kept by (project, image name) for as long as the app runs, so a tile never waits twice.
/// `data` answers nil until the picture is here and the tile draws its colour and mark meanwhile; a host that has no picture, cannot be reached or is older than the app leaves the tile as it is and is asked again
/// the next time a tile asks.
@MainActor @Observable public final class ProjectIconImages {
    private var loaded: [ProjectIconImageRef: Data] = [:]
    @ObservationIgnored private var asking: Set<ProjectIconImageRef> = []
    @ObservationIgnored private let host: SessionsHost

    public init(host: SessionsHost) { self.host = host }

    /// The picture's bytes, nil while it is on its way or when the host has none. Reading it here starts the ask the first time, and the answer changes what this reads, so a view that draws it is drawn again.
    public func data(for ref: ProjectIconImageRef) -> Data? {
        if let known = loaded[ref] { return known }
        if asking.insert(ref).inserted { Task { await load(ref) } }
        return nil
    }

    func load(_ ref: ProjectIconImageRef) async {
        defer { asking.remove(ref) }
        guard let image = try? await host.getProjectIconImage(path: ref.path) else { return }
        loaded[ref] = image.data
    }
}
