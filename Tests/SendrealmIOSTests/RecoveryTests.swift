import Foundation
import XCTest
@testable import SendrealmIOS

// Reuse the suite's isolated defaults, reset hooks and URL protocol.
extension SendrealmIOSTests {
    private var sdk: Sendrealm { Sendrealm.shared }

    private func queueToken(_ token: String = "token", id: String? = "order", type: String? = nil,
                            activity: String? = nil, attributes: String? = nil, send: String? = nil) {
        sdk.registerLiveActivityToken(token, activityId: id, tokenType: type, activityType: activity,
                                      attributesType: attributes, sendId: send) { success, error in
            XCTAssertFalse(success.boolValue)
            XCTAssertEqual(error?.userInfo["code"] as? String, "E_DEVICE_NOT_READY")
        }
    }

    func testOfflineTokenWhitespaceDoesNotCreateDuplicateRegistrations() {
        queueToken(" token ", id: " order ", type: " ios_update ")
        queueToken()
        XCTAssertEqual(sdk.pendingLiveActivityTokenRegistrations.count, 1)
    }

    func testEmptyTokenDoesNotEnterRecoveryQueue() {
        sdk.registerLiveActivityToken("  ", activityId: "a", tokenType: nil) { success, error in
            XCTAssertFalse(success.boolValue)
            XCTAssertEqual(error?.userInfo["code"] as? String, "E_INVALID_LIVE_ACTIVITY_TOKEN")
        }
        XCTAssertTrue(sdk.pendingLiveActivityTokenRegistrations.isEmpty)
    }

    func testTokenRotationKeepsBothPendingRegistrationsInOrder() {
        queueToken("old")
        queueToken("new")
        XCTAssertEqual(sdk.pendingLiveActivityTokenRegistrations.map { $0.token }, ["old", "new"])
    }

    func testSameTokenCanBelongToSeparateActivities() {
        queueToken(id: "a")
        queueToken(id: "b")
        XCTAssertEqual(sdk.pendingLiveActivityTokenRegistrations.compactMap { $0.activityId }, ["a", "b"])
    }

    func testPushToStartAndUpdateRegistrationsRemainIndependent() {
        queueToken(id: nil, type: "ios_push_to_start")
        queueToken(id: nil)
        XCTAssertEqual(sdk.pendingLiveActivityTokenRegistrations.map { $0.tokenType }, ["ios_push_to_start", "ios_update"])
    }

    func testPendingSendAttributionSeparatesUpdates() {
        queueToken(send: " start ")
        queueToken(send: "next")
        XCTAssertEqual(sdk.pendingLiveActivityTokenRegistrations.compactMap { $0.sendId }, ["start", "next"])
    }

    func testActivityTypeIsFallbackWhenAttributesAreWhitespace() {
        queueToken(activity: " Order ", attributes: "  ")
        XCTAssertEqual(sdk.pendingLiveActivityTokenRegistrations.first?.attributesType, "Order")
    }

    func testDifferentAttributesForOneActivityAreNotCollapsed() {
        queueToken(activity: "Order", attributes: "Pickup")
        queueToken(activity: "Order", attributes: "Delivery")
        XCTAssertEqual(sdk.pendingLiveActivityTokenRegistrations.compactMap { $0.attributesType }, ["Pickup", "Delivery"])
    }

    func testAbsentActivityAndSendIDsAreNotStoredAsEmptyStrings() throws {
        queueToken(id: " ", send: "\n")
        let queued = try XCTUnwrap(sdk.pendingLiveActivityTokenRegistrations.first)
        XCTAssertNil(queued.activityId)
        XCTAssertNil(queued.sendId)
    }

    func testPendingRegistrationsAreNotReportedAsNetworkAttempts() {
        queueToken()
        let report = sdk.liveActivityDiagnostics()
        XCTAssertEqual(report["pendingTokenRegistrations"] as? Int, 1)
        XCTAssertEqual(report["registrationAttempts"] as? Int, 0)
        XCTAssertEqual(report["registrationFailures"] as? Int, 0)
    }

    func testOfflineTokenIsStillEligibleForRegistration() {
        queueToken()
        XCTAssertFalse(sdk.hasRegisteredLiveActivityToken(token: "token", activityId: "order", tokenType: "ios_update"))
    }

    func testDeletingOfflineDoesNotTurnIntoRegistration() {
        sdk.deleteLiveActivityToken("token", activityId: "a", tokenType: nil) { success, error in
            XCTAssertFalse(success.boolValue)
            XCTAssertEqual(error?.userInfo["code"] as? String, "E_DEVICE_NOT_READY")
        }
        XCTAssertTrue(sdk.pendingLiveActivityTokenRegistrations.isEmpty)
        XCTAssertTrue(sdk.queuedOperations().isEmpty)
    }

    func testStatusChangePreservesLastKnownAuthorization() {
        sdk.updateLiveActivityStatus("disabled", enabled: false)
        sdk.updateLiveActivityStatus("waiting")
        XCTAssertEqual(sdk.liveActivityDiagnostics()["enabled"] as? Bool, false)
    }

    func testUnknownAuthorizationIsDistinctFromExplicitDenial() {
        XCTAssertTrue(sdk.liveActivityDiagnostics()["enabled"] is NSNull)
        sdk.updateLiveActivityStatus("disabled", enabled: false)
        XCTAssertFalse(sdk.liveActivityDiagnostics()["enabled"] is NSNull)
    }

    #if canImport(ActivityKit)
    private func start(_ id: String = "a", _ send: String? = "s", _ type: String? = nil) {
        sdk.testingTrackLiveActivityReceiptIfNeeded(activityId: id, sendId: send, attributesType: type)
    }

    private func update(_ id: String = "a", _ send: String? = "u", _ type: String? = nil) {
        sdk.testingHandleObservedLiveActivityContentUpdate(activityId: id, sendId: send,
                                                          startSendId: "s", attributesType: type)
    }

    func testEmptyActivityCannotConsumeAStartReceipt() {
        start("")
        XCTAssertTrue(sdk.liveActivityTrackedReceiptActivityIds.isEmpty)
    }

    func testStartReceiptsNormalizeWhitespaceInAttribution() {
        start("a", "s", "Order")
        start("a", " s ", " Order ")
        XCTAssertEqual(sdk.liveActivityTrackedReceiptActivityIds.count, 1)
    }

    func testStartReceiptIsScopedByActivity() {
        start("a")
        start("b")
        XCTAssertEqual(sdk.liveActivityTrackedReceiptActivityIds.count, 2)
    }

    func testReceiptWithoutSendIDDoesNotSuppressLaterAttributedStart() {
        start("a", nil)
        start()
        XCTAssertEqual(sdk.liveActivityTrackedReceiptActivityIds.count, 2)
    }

    func testDistinctActivityTypesDoNotShareStartReceipts() {
        start("a", "s", "Pickup")
        start("a", "s", "Delivery")
        XCTAssertEqual(sdk.liveActivityTrackedReceiptActivityIds.count, 2)
    }

    func testActiveStateAndObservedStartShareOneReceipt() {
        start()
        sdk.testingTrackLiveActivityStateChange(activityId: "a", sendId: "s", activityState: "active")
        XCTAssertEqual(sdk.liveActivityTrackedReceiptActivityIds.count, 1)
    }

    func testOriginalContentIsNotAnUpdateEvenAfterWhitespaceNormalization() {
        update("a", " s ")
        XCTAssertTrue(sdk.liveActivityTrackedUpdateSendIds.isEmpty)
    }

    func testUnattributedContentDoesNotMarkAnUpdateDelivered() {
        update("a", " ")
        XCTAssertTrue(sdk.liveActivityTrackedUpdateSendIds.isEmpty)
    }

    func testBlankActivityIDSkipsContentTracking() {
        update(" ")
        XCTAssertTrue(sdk.liveActivityTrackedUpdateSendIds.isEmpty)
    }

    func testDuplicateContentIsNormalizedBeforeDeduplication() {
        update(" a ", "u")
        update("a", " u ")
        XCTAssertEqual(sdk.liveActivityTrackedUpdateSendIds.count, 1)
    }

    func testASecondSendCanUpdateTheSameActivity() {
        update()
        update("a", "u2")
        XCTAssertEqual(sdk.liveActivityTrackedUpdateSendIds.count, 2)
    }

    func testUpdateReceiptsForSeparateAttributesDoNotCollide() {
        update("a", "u", "Pickup")
        update("a", "u", "Delivery")
        XCTAssertEqual(sdk.liveActivityTrackedUpdateSendIds.count, 2)
    }

    func testEventFieldsOmitEmptyOptionalAttribution() {
        let fields = sdk.testingLiveActivityEventProperties(activityId: "a", sendId: " ", attributesType: "\n")
        XCTAssertEqual(fields as? [String: String], ["activity_id": "a"])
    }

    func testEventFieldsPreserveBothLegacyAndCurrentTypeNames() {
        let fields = sdk.testingLiveActivityEventProperties(activityId: "a", sendId: " s ",
                                                            activityState: "stale", attributesType: " Order ")
        XCTAssertEqual(fields as? [String: String], ["activity_id": "a", "send_id": "s", "activity_state": "stale",
                                                     "activity_type": "Order", "attributes_type": "Order"])
    }

    func testObservedUpdateTokenKeepsLeadingZerosAndSendAttribution() throws {
        sdk.testingHandleObservedLiveActivityUpdateToken(Data([0, 15, 255]), activityId: "a",
                                                        activityType: "Trip", attributesType: "TripInfo", sendId: "s")
        let item = try XCTUnwrap(sdk.pendingLiveActivityTokenRegistrations.first)
        XCTAssertEqual(item.token, "000fff")
        XCTAssertEqual(item.sendId, "s")
        XCTAssertEqual(item.attributesType, "TripInfo")
    }

    func testObservedPushToStartHasNoPerActivityIdentifier() throws {
        sdk.testingHandleObservedPushToStartToken(Data([1]), status: "ready", activityType: "Order", attributesType: nil)
        let item = try XCTUnwrap(sdk.pendingLiveActivityTokenRegistrations.first)
        XCTAssertNil(item.activityId)
        XCTAssertEqual(item.attributesType, "Order")
        XCTAssertEqual(item.tokenType, "ios_push_to_start")
    }

    func testRememberedTokenDoesNotSuppressRegistrationForNewSend() {
        sdk.rememberLiveActivityTokenRegistration(token: "t", activityId: "a", tokenType: "ios_update", sendId: "s")
        sdk.testingRegisterObservedLiveActivityToken("t", activityId: "a", tokenType: "ios_update", sendId: "next")
        XCTAssertEqual(sdk.pendingLiveActivityTokenRegistrations.first?.sendId, "next")
    }
    #endif

    private func enqueue(_ name: String, token: String? = nil) {
        sdk.enqueueOperation(name: name, path: "/v1/test", payload: ["registration_id": token])
    }

    private var names: [String] {
        sdk.queuedOperations().compactMap { $0["name"] as? String }
    }

    func testStaleRegistrationCannotReplaceCurrentToken() {
        sdk.apnsToken = "new"
        enqueue("register", token: "old")
        XCTAssertTrue(names.isEmpty)
    }

    func testRotatingTokenDropsOnlyStaleOperations() {
        sdk.apnsToken = "old"
        enqueue("register", token: "old")
        enqueue("track_open")
        sdk.apnsToken = "new"
        enqueue("register", token: "new")
        sdk.discardStaleSubscriptionOperations()
        XCTAssertEqual(names, ["track_open", "register"])
        let payload = sdk.queuedOperations().last?["payload"] as? [String: Any]
        XCTAssertEqual(payload?["registration_id"] as? String, "new")
    }

    func testTokenlessOptInSurvivesTokenRotation() {
        sdk.apnsToken = "old"
        enqueue("opt_in")
        sdk.apnsToken = "new"
        sdk.discardStaleSubscriptionOperations()
        XCTAssertEqual(names, ["opt_in"])
    }

    func testStaleOptInIsRejectedWhenAlreadyOptedOut() {
        sdk.explicitlyOptedOut = true
        enqueue("opt_in")
        XCTAssertTrue(names.isEmpty)
    }

    func testLateRegistrationFailureAfterOptOutCannotBeRetried() {
        sdk.explicitlyOptedOut = true
        enqueue("register", token: "token")
        XCTAssertTrue(names.isEmpty)
    }

    func testResubscriptionRemovesOldOptOutButKeepsAnalytics() {
        sdk.explicitlyOptedOut = true
        enqueue("opt_out")
        enqueue("track_click")
        sdk.explicitlyOptedOut = false
        sdk.discardStaleSubscriptionOperations()
        XCTAssertEqual(names, ["track_click"])
    }

    func testExplicitIdempotencyKeySurvivesPersistence() {
        sdk.enqueueOperation(name: "track", path: "/v1/track", payload: ["idempotency_key": "fixed"])
        let payload = sdk.queuedOperations().first?["payload"] as? [String: Any]
        XCTAssertEqual(payload?["idempotency_key"] as? String, "fixed")
    }

    func testIndependentRetriesHaveUniqueKeysEvenForIdenticalEvents() {
        sdk.enqueueEvent(eventType: "open")
        sdk.enqueueEvent(eventType: "open")
        let keys = sdk.queuedEvents().compactMap { $0["idempotencyKey"] as? String }
        XCTAssertEqual(Set(keys).count, 2)
    }

    func testTagRemovalRetainsAnExplicitNullThroughSerialization() {
        sdk.enqueueTags(["region": "north", "tier": "pro"])
        sdk.enqueueTags(["region": NSNull()])
        XCTAssertTrue(sdk.queuedTags()["region"] is NSNull)
        XCTAssertEqual(sdk.queuedTags()["tier"] as? String, "pro")
    }

    func testCorruptedEventStoreRecoversOnNextWrite() {
        UserDefaults.standard.set(Data([255]), forKey: sdk.prefsKey("pending_events"))
        sdk.enqueueEvent(eventType: "fresh")
        XCTAssertEqual(sdk.queuedEvents().compactMap { $0["eventType"] as? String }, ["fresh"])
    }

    func testCorruptedTagStoreCannotErasePendingOperations() {
        enqueue("track_open")
        UserDefaults.standard.set(Data("[]".utf8), forKey: sdk.prefsKey("pending_tags"))
        XCTAssertTrue(sdk.queuedTags().isEmpty)
        XCTAssertEqual(names, ["track_open"])
    }

    func testMalformedOperationStoreCanBeReplaced() {
        UserDefaults.standard.set(Data("{}".utf8), forKey: sdk.prefsKey("pending_operations"))
        enqueue("new")
        XCTAssertEqual(names, ["new"])
    }

    func testBackoffDoublesUntilFiveMinuteCap() {
        XCTAssertEqual([1, 2, 8, 9, 20].map { sdk.retryDelay(for: $0) }, [2, 4, 256, 300, 300])
    }

    func testLegacyUnsubscribedTokenRestoresAnOptOut() {
        UserDefaults.standard.set("cached", forKey: sdk.prefsKey("apns_token"))
        sdk.loadState()
        XCTAssertTrue(sdk.explicitlyOptedOut)
    }

    func testLegacySubscribedTokenRemainsActive() {
        UserDefaults.standard.set("cached", forKey: sdk.prefsKey("apns_token"))
        UserDefaults.standard.set(true, forKey: sdk.prefsKey("subscribed"))
        sdk.loadState()
        XCTAssertFalse(sdk.explicitlyOptedOut)
        XCTAssertTrue(sdk.subscribed)
    }

    func testExplicitConsentOverridesLegacyInference() {
        sdk.apnsToken = "cached"
        sdk.subscribed = false
        sdk.explicitlyOptedOut = false
        sdk.persistState()
        sdk.loadState()
        XCTAssertFalse(sdk.explicitlyOptedOut)
    }

    func testClearingIdentityRemovesPersistedUserFields() {
        sdk.userEmail = "fixture@example.test"
        sdk.externalUserId = "user"
        sdk.persistState()
        sdk.userEmail = nil
        sdk.externalUserId = ""
        sdk.persistState()
        sdk.loadState()
        XCTAssertNil(sdk.externalUserId)
        XCTAssertNil(sdk.userEmail)
    }

    func testPartialPresentationUpdateKeepsOtherPreferencesAcrossRestart() {
        sdk.applyForegroundPresentation(["sound": false])
        sdk.applyForegroundPresentation(["badge": false])
        sdk.persistState()
        sdk.foregroundSound = true
        sdk.loadState()
        XCTAssertFalse(sdk.foregroundSound)
        XCTAssertFalse(sdk.foregroundBadge)
        XCTAssertTrue(sdk.foregroundBanner)
    }

    func testUnknownStoredEnvironmentFallsBackToProduction() {
        UserDefaults.standard.set("unknown", forKey: sdk.prefsKey("environment"))
        sdk.loadState()
        XCTAssertEqual(sdk.environment, "production")
    }
}
