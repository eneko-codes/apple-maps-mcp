import Foundation
import Synchronization

final class ResponseCache<Key: Hashable & Sendable, Response: Sendable>: Sendable {

    private struct Entry {
        var stored: ContinuousClock.Instant
        var response: Response
    }

    private let entries = Mutex<[Key: Entry]>([:])
    private let capacity: Int
    private let lifetime: Duration

    init(capacity: Int = Configuration.keptResponses, lifetime: Duration = Configuration.responseLifetime) {
        self.capacity = capacity
        self.lifetime = lifetime
    }

    func response(for key: Key, load: () async throws -> Response) async throws -> Response {
        let now = ContinuousClock.now
        let kept = entries.withLock { entries -> Response? in
            entries = entries.filter { now - $0.value.stored < lifetime }
            return entries[key]?.response
        }
        if let kept { return kept }
        let loaded = try await load()
        entries.withLock { entries in
            entries[key] = Entry(stored: ContinuousClock.now, response: loaded)
            while entries.count > capacity, let oldest = entries.min(by: { $0.value.stored < $1.value.stored }) {
                entries[oldest.key] = nil
            }
        }
        return loaded
    }
}
