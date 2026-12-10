//
//  Taskomatic_iOSTests.swift
//  Taskomatic-iOSTests
//
//  Unit tests for CumulativeTaskCalculator, TaskItem search/recurrence,
//  APIService Firestore REST mapping/auth/errors, DeviceService, and EN/ES localization.
//

import FirebaseAuth
import XCTest
@testable import Taskomatic_iOS

final class Taskomatic_iOSTests: XCTestCase {

    // MARK: - CumulativeTaskCalculator Tests

    func testNormalModeIgnoresMissedDays() throws {
        let result = try CumulativeTaskCalculator.calculate(mode: .normal, base: 10, missedDays: 5)
        XCTAssertEqual(result, 10, accuracy: 0.0001)
    }

    func testCumulativeEuro1WithThreeMissesEqualsFour() throws {
        let result = try CumulativeTaskCalculator.calculate(mode: .cumulative, base: 1, missedDays: 3)
        XCTAssertEqual(result, 4, accuracy: 0.0001)
        XCTAssertEqual(CumulativeTaskCalculator.format(amount: result, unit: "€"), "€4")
    }

    func testPercentage30MinAt50PercentWithOneMissEquals45() throws {
        let result = try CumulativeTaskCalculator.calculate(
            mode: .percentage,
            base: 30,
            missedDays: 1,
            percentageRate: 0.5
        )
        XCTAssertEqual(result, 45, accuracy: 0.0001)
    }

    func testPercentage30MinAt50PercentWithFourMissesUncappedAndCapped() throws {
        let uncapped = try CumulativeTaskCalculator.calculate(
            mode: .percentage,
            base: 30,
            missedDays: 4,
            percentageRate: 0.5
        )
        XCTAssertEqual(uncapped, 90, accuracy: 0.0001)

        let capped = try CumulativeTaskCalculator.calculate(
            mode: .percentage,
            base: 30,
            missedDays: 4,
            percentageRate: 0.5,
            maxQuantity: 60
        )
        XCTAssertEqual(capped, 60, accuracy: 0.0001)
    }

    func testCalculatorValidationErrors() {
        XCTAssertThrowsError(
            try CumulativeTaskCalculator.calculate(mode: .normal, base: 0, missedDays: 0)
        ) { error in
            XCTAssertEqual(error as? CumulativeCalculationError, .invalidBaseQuantity)
        }

        XCTAssertThrowsError(
            try CumulativeTaskCalculator.calculate(mode: .cumulative, base: 10, missedDays: -1)
        ) { error in
            XCTAssertEqual(error as? CumulativeCalculationError, .negativeMissedDays)
        }

        XCTAssertThrowsError(
            try CumulativeTaskCalculator.calculate(mode: .percentage, base: 10, missedDays: 1, percentageRate: -0.2)
        ) { error in
            XCTAssertEqual(error as? CumulativeCalculationError, .invalidPercentageRate)
        }

        XCTAssertThrowsError(
            try CumulativeTaskCalculator.calculate(mode: .percentage, base: 30, missedDays: 2, percentageRate: 0.5, maxQuantity: 20)
        ) { error in
            XCTAssertEqual(error as? CumulativeCalculationError, .maxLessThanBase)
        }
    }

    func testDerivedMissedDaysAcrossCalendarBoundaryAndCompletionReset() {
        let utc = TimeZone(secondsFromGMT: 0)!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc

        let scheduled = calendar.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 23, minute: 0))!
        let threeDaysLaterEarly = calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 0, minute: 5))!

        // Pure derivation: calling repeatedly gives exact same count (no double counting).
        let firstEval = CumulativeTaskCalculator.consecutiveMissedDays(
            scheduledDate: scheduled,
            isCompleted: false,
            referenceDate: threeDaysLaterEarly,
            timeZone: utc
        )
        let secondEval = CumulativeTaskCalculator.consecutiveMissedDays(
            scheduledDate: scheduled,
            isCompleted: false,
            referenceDate: threeDaysLaterEarly,
            timeZone: utc
        )
        XCTAssertEqual(firstEval, 3)
        XCTAssertEqual(secondEval, 3)

        // Completion resets misses and forgives excess.
        let afterCompletion = CumulativeTaskCalculator.consecutiveMissedDays(
            scheduledDate: scheduled,
            isCompleted: true,
            referenceDate: threeDaysLaterEarly,
            timeZone: utc
        )
        XCTAssertEqual(afterCompletion, 0)
    }

    // MARK: - TaskItem Recurrence & Search Tests

    func testDailyRecurrenceReconciliationResetsOnNextDayOnly() {
        let utc = TimeZone(secondsFromGMT: 0)!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc

        let day1 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9, minute: 0))!
        let day1Evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 20, minute: 0))!
        let day2Morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 8, minute: 0))!

        var task = TaskItem(
            title: "Save €1",
            scheduledDate: day1,
            isDailyRecurring: true,
            calculationMode: .cumulative,
            baseQuantity: 1,
            unitLabel: "€"
        )
        task = task.toggledCompletion(at: day1Evening)
        XCTAssertTrue(task.isCompleted)

        // Same day: stays completed.
        let sameDay = task.reconciledForNewDay(referenceDate: day1Evening, timeZone: utc)
        XCTAssertTrue(sameDay.isCompleted)

        // Next day: resets to pending for day 2 (0 misses on day 2 morning).
        let nextDay = task.reconciledForNewDay(referenceDate: day2Morning, timeZone: utc)
        XCTAssertFalse(nextDay.isCompleted)
        XCTAssertEqual(nextDay.missedDays(referenceDate: day2Morning, timeZone: utc), 0)
        XCTAssertEqual(nextDay.calculatedQuantity(referenceDate: day2Morning, timeZone: utc), 1, accuracy: 0.0001)
    }

    func testSearchAndFilterMatchesTitleDescriptionAndDate() {
        let utc = TimeZone(secondsFromGMT: 0)!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc

        let dateA = calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 10, minute: 0))!
        let dateB = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 14, minute: 30))!

        let t1 = TaskItem(id: "1", title: "Read Swift", details: "Chapter 3", scheduledDate: dateA, isCompleted: false)
        let t2 = TaskItem(id: "2", title: "Run 5k", details: "Morning cardio", scheduledDate: dateB, isCompleted: true)

        XCTAssertEqual(TaskItem.filterAndSearch(tasks: [t1, t2], filter: .pending, query: "", timeZone: utc).map(\.id), ["1"])
        XCTAssertEqual(TaskItem.filterAndSearch(tasks: [t1, t2], filter: .completed, query: "", timeZone: utc).map(\.id), ["2"])
        XCTAssertEqual(TaskItem.filterAndSearch(tasks: [t1, t2], filter: .all, query: "cardio", timeZone: utc).map(\.id), ["2"])
        XCTAssertEqual(TaskItem.filterAndSearch(tasks: [t1, t2], filter: .all, query: "2026-12-15", timeZone: utc).map(\.id), ["2"])
    }

    // MARK: - APIService Tests

    @MainActor
    func testAPIServiceFetchEmptyAndCrudWithTokenRefresh() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)
        let tokenProvider = MockTokenProvider(userID: "user_123")
        let api = APIService(session: session, tokenProvider: tokenProvider)

        // 1. Empty Firestore result `{}` returns []
        MockURLProtocol.handler = { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer token_initial")
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data("{}".utf8))
        }
        let empty = try await api.fetchTasks()
        XCTAssertTrue(empty.isEmpty)

        // 2. HTTP 401 triggers forced token refresh once and succeeds
        var attempt = 0
        MockURLProtocol.handler = { request in
            attempt += 1
            if attempt == 1 {
                let unauth = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
                return (unauth, Data("{\"error\":{\"code\":401,\"message\":\"Unauthorized\"}}".utf8))
            }
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer token_refreshed")
            XCTAssertTrue(request.url!.absoluteString.contains("/users/user_123/tasks"))
            let sample = TaskItem(id: "t1", title: "Cloud Task", baseQuantity: 2, unitLabel: "€")
            let doc = FirestoreDocument(name: "projects/taskomatic-ios/databases/(default)/documents/users/user_123/tasks/t1", fields: APIService.fields(from: sample))
            let listData = try JSONEncoder().encode(FirestoreListResponse(documents: [doc]))
            let ok = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (ok, listData)
        }

        let fetched = try await api.fetchTasks()
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.title, "Cloud Task")
        XCTAssertEqual(attempt, 2)
    }

    @MainActor
    func testAPIServiceUnauthenticatedAndHttpError() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)

        let signedOutAPI = APIService(session: session, tokenProvider: MockTokenProvider(userID: nil))
        do {
            _ = try await signedOutAPI.fetchTasks()
            XCTFail("Expected notAuthenticated error")
        } catch let error as APIServiceError {
            XCTAssertEqual(error, .notAuthenticated)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        let authedAPI = APIService(session: session, tokenProvider: MockTokenProvider(userID: "user_123"))
        MockURLProtocol.handler = { request in
            let forbidden = HTTPURLResponse(url: request.url!, statusCode: 403, httpVersion: nil, headerFields: nil)!
            return (forbidden, Data("{\"error\":{\"code\":403,\"message\":\"Missing or insufficient permissions.\"}}".utf8))
        }
        do {
            _ = try await authedAPI.deleteTask(id: "other_task")
            XCTFail("Expected httpError 403")
        } catch let error as APIServiceError {
            XCTAssertEqual(error, .httpError(statusCode: 403, message: "Missing or insufficient permissions."))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - DeviceService & Localization Tests

    @MainActor
    func testDeviceServiceSimulatorTorchPreviewAndSessionRestore() {
        let device = DeviceService.shared
        device.startFocusSession()
        let onResult = device.setTorch(on: true)
        #if targetEnvironment(simulator)
        XCTAssertTrue(onResult.isSimulatedPreview)
        XCTAssertTrue(onResult.isOn)
        #endif
        device.endFocusSessionAndRestore()
        XCTAssertFalse(device.isFocusSessionActive)
        XCTAssertFalse(device.isTorchOn)
    }

    func testEnglishAndSpanishLocalizationsHaveMatchingKeys() throws {
        let bundle = Bundle(for: TaskListViewController.self)
        let enPath = try XCTUnwrap(bundle.path(forResource: "Localizable", ofType: "strings", inDirectory: "en.lproj"))
        let esPath = try XCTUnwrap(bundle.path(forResource: "Localizable", ofType: "strings", inDirectory: "es.lproj"))

        let enDict = try XCTUnwrap(NSDictionary(contentsOfFile: enPath) as? [String: String])
        let esDict = try XCTUnwrap(NSDictionary(contentsOfFile: esPath) as? [String: String])

        XCTAssertEqual(Set(enDict.keys), Set(esDict.keys))
        XCTAssertFalse(enDict.isEmpty)
    }

    func testBundleURLSchemeAndPlistConfiguration() throws {
        XCTAssertTrue(AuthService.isPlistValidForTaskomatic())
        let plistPath = try XCTUnwrap(Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"))
        let plistDict = try XCTUnwrap(NSDictionary(contentsOfFile: plistPath) as? [String: Any])
        let reversedClientID = try XCTUnwrap(plistDict["REVERSED_CLIENT_ID"] as? String)
        let clientID = try XCTUnwrap(plistDict["CLIENT_ID"] as? String)
        XCTAssertFalse(clientID.isEmpty)

        let urlTypes = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])
        let allSchemes = urlTypes.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        XCTAssertTrue(allSchemes.contains("app-1-425646775505-ios-35e952c158efe273f779f0"))
        XCTAssertTrue(allSchemes.contains(reversedClientID))
    }

    // MARK: - Live Firebase Integration Test

    @MainActor
    func testLiveFirebaseAuthAndFirestoreEndToEndSync() async throws {
        try XCTSkipUnless(
            AuthService.isPlistValidForTaskomatic(),
            "GoogleService-Info.plist missing or mismatched; skipping live Firebase integration test."
        )

        let timestamp = Int(Date().timeIntervalSince1970)
        let suffix = UUID().uuidString.prefix(6).lowercased()
        let userAEmail = "taskomatic.e2e.a.\(timestamp).\(suffix)@example.com"
        let userBEmail = "taskomatic.e2e.b.\(timestamp).\(suffix)@example.com"
        let password = "Taskomatic!2026"

        try? AuthService.shared.signOut()

        // 1. Register User A and create + verify a cumulative task in Firestore
        try await AuthService.shared.register(email: userAEmail, password: password)
        guard let uidA = await AuthService.shared.currentUserID() else {
            XCTFail("Expected signed-in uid for User A")
            return
        }

        let created = try await APIService.shared.createTask(
            TaskItem(
                title: "Save €1 E2E",
                details: "Live integration check",
                isDailyRecurring: true,
                calculationMode: .cumulative,
                baseQuantity: 1,
                unitLabel: "€"
            )
        )
        XCTAssertEqual(created.title, "Save €1 E2E")

        let initialFetch = try await APIService.shared.fetchTasks()
        XCTAssertTrue(initialFetch.contains(where: { $0.id == created.id && $0.isCompleted == false }))

        let updated = try await APIService.shared.updateTask(created.toggledCompletion(at: Date()))
        XCTAssertTrue(updated.isCompleted)

        try AuthService.shared.signOut()

        // 2. Register User B and verify account isolation (empty task list + HTTP 403 on User A path)
        try await AuthService.shared.register(email: userBEmail, password: password)
        let userBTasks = try await APIService.shared.fetchTasks()
        XCTAssertTrue(userBTasks.isEmpty)

        let userBToken = try await AuthService.shared.idToken(forcingRefresh: false)
        let crossAccountURL = URL(string: "\(APIService.firestoreBaseURL())/users/\(uidA)/tasks")!
        var crossRequest = URLRequest(url: crossAccountURL)
        crossRequest.setValue("Bearer \(userBToken)", forHTTPHeaderField: "Authorization")
        let (_, crossResponse) = try await URLSession.shared.data(for: crossRequest)
        let crossHTTP = try XCTUnwrap(crossResponse as? HTTPURLResponse)
        XCTAssertEqual(crossHTTP.statusCode, 403)

        // Delete User B test account
        if let userB = AuthService.shared.currentUser {
            try await userB.delete()
        }
        try? AuthService.shared.signOut()

        // 3. Re-authenticate User A (second session) and verify persisted update + cleanup
        try await AuthService.shared.signIn(email: userAEmail, password: password)
        let syncedFetch = try await APIService.shared.fetchTasks()
        let persisted = try XCTUnwrap(syncedFetch.first(where: { $0.id == created.id }))
        XCTAssertTrue(persisted.isCompleted)

        try await APIService.shared.deleteTask(id: created.id)
        let afterDelete = try await APIService.shared.fetchTasks()
        XCTAssertFalse(afterDelete.contains(where: { $0.id == created.id }))

        if let userA = AuthService.shared.currentUser {
            try await userA.delete()
        }
        try? AuthService.shared.signOut()
    }
}

// MARK: - Test Doubles

private final class MockTokenProvider: AuthTokenProviding, @unchecked Sendable {
    private let userID: String?

    init(userID: String?) {
        self.userID = userID
    }

    func currentUserID() async -> String? {
        userID
    }

    func idToken(forcingRefresh: Bool) async throws -> String {
        guard userID != nil else { throw APIServiceError.notAuthenticated }
        return forcingRefresh ? "token_refreshed" : "token_initial"
    }
}

private final class MockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
