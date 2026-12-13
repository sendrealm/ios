import SendrealmIOS
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    private var silentSubscription: SendrealmSilentNotificationSubscription?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        Sendrealm.configure()
        // A background launch can arrive before the demo view model exists.
        silentSubscription = Sendrealm.shared.addSilentNotificationListener { event in
            if event.payload.data["kind"] as? String == "inbox_changed" {
                UserDefaults.standard.set(true, forKey: "inboxNeedsRefresh")
            }
        }
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        Sendrealm.didRegisterForRemoteNotifications(withDeviceToken: deviceToken)
        NotificationCenter.default.post(
            name: .sendrealmDemoLog,
            object: "APNs token received"
        )
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        NotificationCenter.default.post(
            name: .sendrealmDemoLog,
            object: "APNs registration failed: \(error.localizedDescription)"
        )
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        Sendrealm.didReceiveRemoteNotification(
            userInfo as NSDictionary,
            fetchCompletionHandler: completionHandler
        )
    }
}

extension Notification.Name {
    static let sendrealmDemoLog = Notification.Name("SendrealmDemoLog")
}
