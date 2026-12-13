# Sendrealm iOS SDK Changelog

## 0.2.0 - 2026-12-13

### Added
- Register for APNs without requesting alert permission using `registerForDataOnlyPush`.
- Receive silent pushes with `addSilentNotificationListener` and remove the subscription with `remove()`.
- Forward the background fetch completion handler to support asynchronous work in a runtime bridge.

### Fixed
- Suppress presentation and engagement events for data-only pushes and count a forwarded receipt once.
- Keep explicit opt-outs in effect across restarts, token rotation and queued registration retries.

## 0.1.2 - 2026-07-02

### Changed
- Increase native pending queue retention from 100 to 1000 items.

## 0.1.1 - 2026-06-28

### Changed
- Point README users to the public Sendrealm docs.
- Update the reported SDK version.

## 0.1.0 - 2026-06-28

### Added
- Initial native Swift APNs SDK with device initialization, APNs token registration, permission requests, SDK state, identity, subscription controls, tags, event tracking, offline queues, foreground/open handling, payload normalization, APNs environment support, and rich notification helper.

### Migration Notes
- This is the first public iOS SDK baseline.
