import Foundation

nonisolated final class AccountSession: @unchecked Sendable {
    private let lock = NSLock()
    private var generation = UUID()
    private var enabled = true
    private var ready = true

    var isActive: Bool { lock.withLock { enabled && ready } }

    func beginRestoration() {
        lock.withLock {
            enabled = true
            ready = false
        }
    }

    var id: UUID? {
        lock.withLock { enabled ? generation : nil }
    }

    func invalidate() {
        lock.withLock {
            generation = UUID()
            enabled = false
        }
    }

    func activate() {
        lock.withLock {
            enabled = true
            ready = true
        }
    }

    func isCurrent(_ id: UUID?) -> Bool {
        lock.withLock { enabled && id == generation }
    }

    func withCurrent<T>(_ id: UUID?, operation: () throws -> T) throws -> T {
        try lock.withLock {
            guard enabled, id == generation else { throw CancellationError() }
            return try operation()
        }
    }
}
