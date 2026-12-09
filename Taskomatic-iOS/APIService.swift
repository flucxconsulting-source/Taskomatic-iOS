//
//  APIService.swift
//  Taskomatic-iOS
//
//  Firestore REST API client using URLSession and Codable.
//  Stores tasks at users/{uid}/tasks/{taskId} with Firebase ID token bearer auth,
//  typed JSON mapping, HTTP error handling, token refresh on 401, and empty results.
//

import FirebaseCore
import Foundation

/// Typed errors returned by Firestore REST operations.
nonisolated enum APIServiceError: LocalizedError, Equatable, Sendable {
    case notAuthenticated
    case invalidURL
    case invalidResponse
    case httpError(statusCode: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:
            return L("api.notAuthenticated")
        case .invalidURL:
            return L("api.invalidResponse")
        case .invalidResponse:
            return L("api.invalidResponse")
        case .httpError(let code, let message):
            return LF("api.httpError", code, message)
        }
    }
}

// MARK: - Firestore REST Codable Wire Models

nonisolated struct FirestoreValue: Codable, Equatable, Sendable {
    var stringValue: String?
    var booleanValue: Bool?
    var integerValue: String?
    var doubleValue: Double?
    var timestampValue: String?
    var nullValue: String?

    init(string: String) { self.stringValue = string }
    init(bool: Bool) { self.booleanValue = bool }
    init(int: Int) { self.integerValue = String(int) }
    init(double: Double) { self.doubleValue = double }
    init(date: Date) { self.timestampValue = FirestoreDateCodec.string(from: date) }
    static let null = FirestoreValue(nullValue: "NULL_VALUE")

    private init(nullValue: String) {
        self.nullValue = nullValue
    }

    var asDouble: Double? {
        if let doubleValue { return doubleValue }
        if let integerValue, let parsed = Double(integerValue) { return parsed }
        return nil
    }

    var asInt: Int? {
        if let integerValue, let parsed = Int(integerValue) { return parsed }
        if let doubleValue { return Int(doubleValue) }
        return nil
    }

    var asDate: Date? {
        guard let timestampValue else { return nil }
        return FirestoreDateCodec.date(from: timestampValue)
    }
}

nonisolated struct FirestoreDocument: Codable, Equatable, Sendable {
    let name: String?
    let fields: [String: FirestoreValue]?
}

nonisolated struct FirestoreDocumentWrite: Codable, Equatable, Sendable {
    let fields: [String: FirestoreValue]
}

nonisolated struct FirestoreListResponse: Codable, Equatable, Sendable {
    let documents: [FirestoreDocument]?
}

nonisolated private struct FirestoreErrorEnvelope: Codable, Sendable {
    struct Body: Codable, Sendable {
        let code: Int?
        let message: String?
        let status: String?
    }
    let error: Body?
}

nonisolated enum FirestoreDateCodec {
    static func string(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: date)
    }

    static func date(from string: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: string) {
            return date
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: string)
    }
}

// MARK: - APIService

nonisolated final class APIService: Sendable {
    static let shared = APIService()
    static let defaultProjectID = "taskomatic-ios-4d42c"

    static func firestoreBaseURL(projectID: String = defaultProjectID) -> String {
        "https://firestore.googleapis.com/v1/projects/\(projectID)/databases/(default)/documents"
    }

    private let baseURLOverride: String?
    private let session: URLSession
    private let tokenProvider: any AuthTokenProviding
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(
        baseURL: String? = nil,
        session: URLSession = .shared,
        tokenProvider: any AuthTokenProviding = AuthService.shared
    ) {
        self.baseURLOverride = baseURL
        self.session = session
        self.tokenProvider = tokenProvider
    }

    private func resolvedBaseURL() async -> String {
        if let baseURLOverride {
            return baseURLOverride
        }
        let configuredProjectID = await MainActor.run {
            FirebaseApp.app()?.options.projectID
        }
        return Self.firestoreBaseURL(projectID: configuredProjectID ?? Self.defaultProjectID)
    }

    // MARK: - Public CRUD

    /// Lists all tasks for the signed-in user at `users/{uid}/tasks`.
    func fetchTasks() async throws -> [TaskItem] {
        let uid = try await requireUserID()
        let baseURL = await resolvedBaseURL()
        guard let url = URL(string: "\(baseURL)/users/\(uid)/tasks") else {
            throw APIServiceError.invalidURL
        }

        let data = try await performRequest(url: url, method: "GET", body: nil)
        let response = try decoder.decode(FirestoreListResponse.self, from: data)
        guard let documents = response.documents, !documents.isEmpty else {
            return []
        }
        return documents.compactMap { Self.task(from: $0) }
    }

    /// Creates a new task document at `users/{uid}/tasks?documentId={task.id}`.
    func createTask(_ task: TaskItem) async throws -> TaskItem {
        let uid = try await requireUserID()
        let baseURL = await resolvedBaseURL()
        var components = URLComponents(string: "\(baseURL)/users/\(uid)/tasks")
        components?.queryItems = [URLQueryItem(name: "documentId", value: task.id)]
        guard let url = components?.url else {
            throw APIServiceError.invalidURL
        }

        let payload = FirestoreDocumentWrite(fields: Self.fields(from: task))
        let body = try encoder.encode(payload)
        let data = try await performRequest(url: url, method: "POST", body: body)
        let document = try decoder.decode(FirestoreDocument.self, from: data)
        return Self.task(from: document) ?? task
    }

    /// Updates an existing task document at `users/{uid}/tasks/{task.id}`.
    func updateTask(_ task: TaskItem) async throws -> TaskItem {
        let uid = try await requireUserID()
        let baseURL = await resolvedBaseURL()
        guard let url = URL(string: "\(baseURL)/users/\(uid)/tasks/\(task.id)") else {
            throw APIServiceError.invalidURL
        }

        let payload = FirestoreDocumentWrite(fields: Self.fields(from: task))
        let body = try encoder.encode(payload)
        let data = try await performRequest(url: url, method: "PATCH", body: body)
        let document = try decoder.decode(FirestoreDocument.self, from: data)
        return Self.task(from: document) ?? task
    }

    /// Deletes a task document at `users/{uid}/tasks/{taskID}`.
    func deleteTask(id taskID: String) async throws {
        let uid = try await requireUserID()
        let baseURL = await resolvedBaseURL()
        guard let url = URL(string: "\(baseURL)/users/\(uid)/tasks/\(taskID)") else {
            throw APIServiceError.invalidURL
        }

        _ = try await performRequest(url: url, method: "DELETE", body: nil)
    }

    // MARK: - Networking + Token Refresh

    private func requireUserID() async throws -> String {
        guard let uid = await tokenProvider.currentUserID(), !uid.isEmpty else {
            throw APIServiceError.notAuthenticated
        }
        return uid
    }

    private func performRequest(
        url: URL,
        method: String,
        body: Data?,
        didRefreshToken: Bool = false
    ) async throws -> Data {
        let token = try await tokenProvider.idToken(forcingRefresh: didRefreshToken)

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIServiceError.invalidResponse
        }

        // On HTTP 401, force-refresh Firebase ID token once and retry.
        if http.statusCode == 401 && !didRefreshToken {
            return try await performRequest(url: url, method: method, body: body, didRefreshToken: true)
        }

        guard (200...299).contains(http.statusCode) else {
            let decodedError = try? decoder.decode(FirestoreErrorEnvelope.self, from: data)
            let message = decodedError?.error?.message
                ?? String(data: data, encoding: .utf8)
                ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw APIServiceError.httpError(statusCode: http.statusCode, message: message)
        }

        return data
    }

    // MARK: - Document <-> TaskItem Mapping

    static func fields(from task: TaskItem) -> [String: FirestoreValue] {
        var map: [String: FirestoreValue] = [
            "id": FirestoreValue(string: task.id),
            "title": FirestoreValue(string: task.title),
            "details": FirestoreValue(string: task.details),
            "scheduledDate": FirestoreValue(date: task.scheduledDate),
            "isDailyRecurring": FirestoreValue(bool: task.isDailyRecurring),
            "reminderEnabled": FirestoreValue(bool: task.reminderEnabled),
            "isCompleted": FirestoreValue(bool: task.isCompleted),
            "calculationMode": FirestoreValue(string: task.calculationMode.rawValue),
            "baseQuantity": FirestoreValue(double: task.baseQuantity),
            "unitLabel": FirestoreValue(string: task.unitLabel),
            "percentageRate": FirestoreValue(double: task.percentageRate),
            "createdAt": FirestoreValue(date: task.createdAt),
            "updatedAt": FirestoreValue(date: task.updatedAt)
        ]

        if let completedAt = task.completedAt {
            map["completedAt"] = FirestoreValue(date: completedAt)
        } else {
            map["completedAt"] = .null
        }

        if let maxQuantity = task.maxQuantity {
            map["maxQuantity"] = FirestoreValue(double: maxQuantity)
        } else {
            map["maxQuantity"] = .null
        }

        return map
    }

    static func task(from document: FirestoreDocument) -> TaskItem? {
        guard let fields = document.fields else { return nil }
        let pathID = document.name?.split(separator: "/").last.map(String.init)
        guard let id = fields["id"]?.stringValue ?? pathID, !id.isEmpty,
              let title = fields["title"]?.stringValue else {
            return nil
        }

        let modeString = fields["calculationMode"]?.stringValue ?? TaskCalculationMode.normal.rawValue
        let mode = TaskCalculationMode(rawValue: modeString) ?? .normal

        return TaskItem(
            id: id,
            title: title,
            details: fields["details"]?.stringValue ?? "",
            scheduledDate: fields["scheduledDate"]?.asDate ?? Date(),
            isDailyRecurring: fields["isDailyRecurring"]?.booleanValue ?? false,
            reminderEnabled: fields["reminderEnabled"]?.booleanValue ?? false,
            isCompleted: fields["isCompleted"]?.booleanValue ?? false,
            completedAt: fields["completedAt"]?.asDate,
            calculationMode: mode,
            baseQuantity: fields["baseQuantity"]?.asDouble ?? 1.0,
            unitLabel: fields["unitLabel"]?.stringValue ?? "",
            percentageRate: fields["percentageRate"]?.asDouble ?? 0.0,
            maxQuantity: fields["maxQuantity"]?.asDouble,
            createdAt: fields["createdAt"]?.asDate ?? Date(),
            updatedAt: fields["updatedAt"]?.asDate ?? Date()
        )
    }
}
