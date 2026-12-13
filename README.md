# Sendrealm iOS SDK

iOS SDK for Sendrealm mobile push notifications.

Full installation, setup, and API documentation is maintained at:

https://docs.sendrealm.com

CocoaPods package: `SendrealmIOS`

## Data-only pushes

Enable Push Notifications and **Background Modes → Remote notifications**.
Install the listener at app launch, even when iOS starts the app in the background.

```swift
Sendrealm.configure()
let subscription = Sendrealm.shared.addSilentNotificationListener { event in
    if event.payload.data["kind"] as? String == "inbox_changed" {
        UserDefaults.standard.set(true, forKey: "inboxNeedsRefresh")
    }
}
Sendrealm.shared.initialize([
    "appId": "YOUR_SENDREALM_APP_ID",
    "registerForDataOnlyPush": true
]) { _, _ in }
```

Forward the APNs token and fetch completion as shown in the
[demo app delegate](Example/SendrealmIOSDemo/AppDelegate.swift).
The SDK calls the completion handler for you. Keep listener work short and
call `subscription.remove()` when you no longer need updates.

`registerForDataOnlyPush` registers for APNs without requesting alert
permission. Call `requestPermission` separately if you want visible notifications.
An explicit `optOut` stays in effect until `optIn`.

Send a [data-only push](https://docs.sendrealm.com/api-reference/endpoint/send-push-notification#data-only-pushes)
with `data.kind` set to `inbox_changed` to try the demo. iOS may delay or skip
background delivery, so refresh app state on launch as well.
