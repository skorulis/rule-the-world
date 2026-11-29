import ASKCore
import BackgroundTasks
import Foundation
import OSLog
import UIKit

@MainActor
final class BackgroundVisitSyncScheduler {
    static let refreshTaskIdentifier = "com.skorulis.RuleTheWorld.visit-sync"
    static let minimumInterval: TimeInterval = 3600
    static let lastAttemptKey = "background-visit-sync-last-attempt"

    typealias BackgroundTimeRunner = @MainActor (@escaping @MainActor () async -> Void) async -> Void

    private let syncService: HexVisitSyncService
    private let store: HexVisitLogStore
    private let tokenStore: AuthTokenStore
    private let keyValueStore: PKeyValueStore
    private let now: @MainActor () -> Date
    private let submitRefresh: @MainActor (Date) throws -> Void
    private let withBackgroundTime: BackgroundTimeRunner
    private let cancelRefresh: @MainActor () -> Void

    init(
        syncService: HexVisitSyncService,
        store: HexVisitLogStore,
        tokenStore: AuthTokenStore,
        keyValueStore: PKeyValueStore,
        now: @escaping @MainActor () -> Date = { Date() },
        submitRefresh: @escaping @MainActor (Date) throws -> Void = BackgroundVisitSyncScheduler.submitAppRefresh,
        withBackgroundTime: @escaping BackgroundTimeRunner = BackgroundVisitSyncScheduler.runWithBackgroundTime,
        cancelRefresh: @escaping @MainActor () -> Void = {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: BackgroundVisitSyncScheduler.refreshTaskIdentifier)
        }
    ) {
        self.syncService = syncService
        self.store = store
        self.tokenStore = tokenStore
        self.keyValueStore = keyValueStore
        self.now = now
        self.submitRefresh = submitRefresh
        self.withBackgroundTime = withBackgroundTime
        self.cancelRefresh = cancelRefresh
    }

    private var lastAttempt: Date {
        get { keyValueStore.date(forKey: Self.lastAttemptKey) ?? .distantPast }
        set { keyValueStore.set(date: newValue, forKey: Self.lastAttemptKey) }
    }

    private var visitTask: Task<Void, Never>?
    private var visitTaskID: UUID?

    func stop() {
        visitTask?.cancel()
        visitTask = nil
        visitTaskID = nil
        cancelRefresh()
        keyValueStore.removeObject(forKey: Self.lastAttemptKey)
    }

    func visitRecordedInBackground() {
        guard store.session.isActive, visitTask == nil else { return }
        let id = store.session.id
        let taskID = UUID()
        visitTaskID = taskID
        visitTask = Task {
            defer {
                if visitTaskID == taskID {
                    visitTask = nil
                    visitTaskID = nil
                }
            }
            guard store.session.isCurrent(id) else { return }
            await syncIfDue()
        }
    }

    func appDidEnterBackground() async {
        let id = store.session.id
        guard store.session.isActive, store.session.isCurrent(id), tokenStore.token != nil else { return }
        lastAttempt = max(lastAttempt, now())
        await scheduleRefreshIfNeeded(accountID: id)
    }

    func performRefresh() async {
        let id = store.session.id
        if store.session.isActive, tokenStore.token != nil, await hasPendingVisits(), store.session.isCurrent(id) {
            await sync(accountID: id)
        }
        await scheduleRefreshIfNeeded(accountID: id)
    }

    func syncIfDue() async {
        let id = store.session.id
        guard store.session.isActive, tokenStore.token != nil,
              now() >= lastAttempt.addingTimeInterval(Self.minimumInterval),
              await hasPendingVisits(), store.session.isCurrent(id) else { return }
        await sync(accountID: id)
        await scheduleRefreshIfNeeded(accountID: id)
    }

    private func sync(accountID: UUID?) async {
        guard store.session.isCurrent(accountID), !Task.isCancelled else { return }
        lastAttempt = now()
        await withBackgroundTime { [self] in
            guard store.session.isCurrent(accountID), !Task.isCancelled else { return }
            do {
                try await syncService.syncPendingVisits()
            } catch is CancellationError {
                return
            } catch {
                Logger().error("Background visit upload failed; pending visits will be retried.")
            }
        }
    }

    private func scheduleRefreshIfNeeded(accountID: UUID?) async {
        guard store.session.isActive, tokenStore.token != nil, await hasPendingVisits(),
              store.session.isCurrent(accountID), !Task.isCancelled else { return }
        do {
            try submitRefresh(max(now(), lastAttempt.addingTimeInterval(Self.minimumInterval)))
        } catch {
            Logger().error("Failed to schedule background visit sync: \(error)")
        }
    }

    private func hasPendingVisits() async -> Bool {
        (try? await store.pending(limit: 1).isEmpty == false) ?? false
    }

    static func submitAppRefresh(earliest: Date) throws {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskIdentifier)
        request.earliestBeginDate = earliest
        try BGTaskScheduler.shared.submit(request)
    }

    static func runWithBackgroundTime(_ operation: @escaping @MainActor () async -> Void) async {
        let application = UIApplication.shared
        let task = Task { await operation() }
        let backgroundTask = BackgroundTaskHandle()
        backgroundTask.identifier = application.beginBackgroundTask(withName: "VisitSync") {
            task.cancel()
            backgroundTask.end(in: application)
        }
        await task.value
        backgroundTask.end(in: application)
    }
}

@MainActor
private final class BackgroundTaskHandle {
    var identifier: UIBackgroundTaskIdentifier = .invalid

    func end(in application: UIApplication) {
        guard identifier != .invalid else { return }
        application.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
