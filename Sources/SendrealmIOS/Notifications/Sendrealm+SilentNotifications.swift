import Foundation
import UIKit

public struct SendrealmSilentNotificationEvent {
    public struct Payload {
        public let data: [String: Any]
        public let metadata: [String: Any]
    }

    public let payload: Payload
    public let notificationId: String?
    public let isForeground: Bool
}

public final class SendrealmSilentNotificationSubscription {
    private let removeListener: () -> Void

    fileprivate init(removeListener: @escaping () -> Void) {
        self.removeListener = removeListener
    }

    public func remove() {
        removeListener()
    }
}

public extension Sendrealm {
    /// Install at app launch so background starts can receive data before any views appear.
    @discardableResult
    func addSilentNotificationListener(
        _ listener: @escaping (SendrealmSilentNotificationEvent) -> Void
    ) -> SendrealmSilentNotificationSubscription {
        silentNotifications.add(listener)
    }

    /// A runtime bridge can finish background work asynchronously. Foreground events
    /// and legacy silent pushes still use the normal delegate.
    @objc(setDataOnlyPushBackgroundHandler:)
    static func setDataOnlyPushBackgroundHandler(
        _ handler: ((NSDictionary, @escaping (UIBackgroundFetchResult) -> Void) -> Void)?
    ) {
        shared.silentNotifications.setBackgroundHandler(handler)
    }
}

final class SilentNotificationDispatcher {
    typealias Listener = (SendrealmSilentNotificationEvent) -> Void
    typealias BackgroundHandler = (NSDictionary, @escaping (UIBackgroundFetchResult) -> Void) -> Void
    private let lock = NSLock()
    private var listeners: [UUID: Listener] = [:]
    private var backgroundHandler: BackgroundHandler?
    private var recentReceipts: [String: TimeInterval] = [:]
    var backgroundTimeout: TimeInterval = 25

    func add(_ listener: @escaping Listener) -> SendrealmSilentNotificationSubscription {
        let id = UUID()
        lock.withLock { listeners[id] = listener }
        return SendrealmSilentNotificationSubscription { [weak self] in
            self?.lock.withLock { self?.listeners[id] = nil }
        }
    }

    func setBackgroundHandler(_ handler: BackgroundHandler?) {
        lock.withLock { backgroundHandler = handler }
    }

    // The same receipt can be forwarded by both AppDelegate and UNUserNotificationCenter.
    func claim(_ id: String) -> Bool {
        lock.withLock {
            let now = ProcessInfo.processInfo.systemUptime
            recentReceipts = recentReceipts.filter { now - $0.value < 30 }
            guard recentReceipts[id] == nil else { return false }
            recentReceipts[id] = now
            return true
        }
    }

    func dispatch(
        _ body: NSDictionary,
        emitDelegateEvent: () -> Void,
        completion: ((UIBackgroundFetchResult) -> Void)?
    ) {
        let payload = body["payload"] as? [String: Any]
        let event = SendrealmSilentNotificationEvent(
            payload: .init(
                data: payload?["data"] as? [String: Any] ?? [:],
                metadata: payload?["metadata"] as? [String: Any] ?? [:]
            ),
            notificationId: body["notificationId"] as? String,
            isForeground: body["isForeground"] as? Bool == true
        )
        let (callbacks, handler) = lock.withLock { (Array(listeners.values), backgroundHandler) }
        for callback in callbacks { callback(event) }
        guard !event.isForeground, body["dataOnly"] as? Bool == true, let handler else {
            emitDelegateEvent()
            completion?(.newData)
            return
        }

        let finish = FetchCompletion(completion)
        DispatchQueue.main.asyncAfter(deadline: .now() + backgroundTimeout) {
            finish.call(.failed)
        }
        handler(body, finish.call)
    }
}

private final class FetchCompletion {
    private let lock = NSLock()
    private var callback: ((UIBackgroundFetchResult) -> Void)?

    init(_ callback: ((UIBackgroundFetchResult) -> Void)?) {
        self.callback = callback
    }

    func call(_ result: UIBackgroundFetchResult) {
        let callback = lock.withLock {
            defer { self.callback = nil }
            return self.callback
        }
        callback?(result)
    }
}
