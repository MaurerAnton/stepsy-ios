// SPDX-License-Identifier: GPL-3.0-only
// Pedometer/PedometerProvider.swift - Injectable pedometer provider with CoreMotion CMPedometer implementation.

import Foundation
import CoreMotion

public struct PedometerDataSnapshot: Equatable, Sendable {
    public let steps: Int
    public let distanceMeters: Double?
    public let startDate: Date
    public let endDate: Date

    public init(steps: Int, distanceMeters: Double? = nil, startDate: Date, endDate: Date) {
        self.steps = steps
        self.distanceMeters = distanceMeters
        self.startDate = startDate
        self.endDate = endDate
    }
}

public enum PedometerAuthorizationStatus: Equatable, Sendable {
    case authorized
    case denied
    case restricted
    case notDetermined
}

public protocol PedometerProvider: AnyObject {
    var isStepCountingAvailable: Bool { get }
    var isDistanceAvailable: Bool { get }
    var authorizationStatus: PedometerAuthorizationStatus { get }
    func requestAuthorization(_ completion: @escaping (PedometerAuthorizationStatus) -> Void)
    func queryPedometerData(from start: Date, to end: Date, completion: @escaping (Result<PedometerDataSnapshot, Error>) -> Void)
    func startUpdates(from start: Date, handler: @escaping (Result<PedometerDataSnapshot, Error>) -> Void)
    func stopUpdates()
}

public final class CoreMotionPedometerProvider: PedometerProvider {
    private let pedometer = CMPedometer()
    private var isUpdating = false

    public init() {}

    public var isStepCountingAvailable: Bool {
        CMPedometer.isStepCountingAvailable()
    }

    public var isDistanceAvailable: Bool {
        CMPedometer.isDistanceAvailable()
    }

    public var authorizationStatus: PedometerAuthorizationStatus {
        switch CMPedometer.authorizationStatus() {
        case .authorized: return .authorized
        case .denied: return .denied
        case .restricted: return .restricted
        default: return .notDetermined
        }
    }

    public func requestAuthorization(_ completion: @escaping (PedometerAuthorizationStatus) -> Void) {
        let now = Date()
        let start = now.addingTimeInterval(-60)
        pedometer.queryPedometerData(from: start, to: now) { _, _ in
            DispatchQueue.main.async {
                completion(self.authorizationStatus)
            }
        }
    }

    public func queryPedometerData(
        from start: Date,
        to end: Date,
        completion: @escaping (Result<PedometerDataSnapshot, Error>) -> Void
    ) {
        pedometer.queryPedometerData(from: start, to: end) { data, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            let steps = data?.numberOfSteps.intValue ?? 0
            let dist = data?.distance?.doubleValue
            let snap = PedometerDataSnapshot(
                steps: steps,
                distanceMeters: dist,
                startDate: data?.startDate ?? start,
                endDate: data?.endDate ?? end
            )
            completion(.success(snap))
        }
    }

    public func startUpdates(from start: Date, handler: @escaping (Result<PedometerDataSnapshot, Error>) -> Void) {
        isUpdating = true
        pedometer.startUpdates(from: start) { data, error in
            if let error = error {
                handler(.failure(error))
                return
            }
            let steps = data?.numberOfSteps.intValue ?? 0
            let dist = data?.distance?.doubleValue
            let snap = PedometerDataSnapshot(
                steps: steps,
                distanceMeters: dist,
                startDate: data?.startDate ?? start,
                endDate: data?.endDate ?? Date()
            )
            handler(.success(snap))
        }
    }

    public func stopUpdates() {
        if isUpdating {
            pedometer.stopUpdates()
            isUpdating = false
        }
    }
}

/// Deterministic pedometer used in unit tests and Simulator / UI-test simulation mode.
public final class SimulatedPedometerProvider: PedometerProvider {
    public var isStepCountingAvailable: Bool
    public var isDistanceAvailable: Bool
    public var authorizationStatus: PedometerAuthorizationStatus
    public private(set) var cumulativeSteps: Int
    public private(set) var isUpdating = false
    public private(set) var updateStartDate: Date?
    private var updateHandler: ((Result<PedometerDataSnapshot, Error>) -> Void)?
    public var queryResult: Result<PedometerDataSnapshot, Error>?

    public init(
        available: Bool = true,
        distanceAvailable: Bool = true,
        authorizationStatus: PedometerAuthorizationStatus = .authorized,
        initialSteps: Int = 0
    ) {
        self.isStepCountingAvailable = available
        self.isDistanceAvailable = distanceAvailable
        self.authorizationStatus = authorizationStatus
        self.cumulativeSteps = initialSteps
    }

    public func requestAuthorization(_ completion: @escaping (PedometerAuthorizationStatus) -> Void) {
        if authorizationStatus == .notDetermined {
            authorizationStatus = .authorized
        }
        completion(authorizationStatus)
    }

    public func queryPedometerData(
        from start: Date,
        to end: Date,
        completion: @escaping (Result<PedometerDataSnapshot, Error>) -> Void
    ) {
        if let custom = queryResult {
            completion(custom)
            return
        }
        completion(.success(PedometerDataSnapshot(
            steps: cumulativeSteps,
            distanceMeters: nil,
            startDate: start,
            endDate: end
        )))
    }

    public func startUpdates(from start: Date, handler: @escaping (Result<PedometerDataSnapshot, Error>) -> Void) {
        isUpdating = true
        updateStartDate = start
        updateHandler = handler
    }

    public func stopUpdates() {
        isUpdating = false
        updateHandler = nil
    }

    /// Records additional steps and pushes an update if active updates are running.
    public func emitSteps(delta: Int, at date: Date = Date()) {
        guard delta > 0 else { return }
        cumulativeSteps += delta
        let snap = PedometerDataSnapshot(
            steps: cumulativeSteps,
            distanceMeters: nil,
            startDate: updateStartDate ?? date,
            endDate: date
        )
        updateHandler?(.success(snap))
    }

    public func setCumulativeSteps(_ steps: Int, at date: Date = Date()) {
        cumulativeSteps = steps
        let snap = PedometerDataSnapshot(
            steps: cumulativeSteps,
            distanceMeters: nil,
            startDate: updateStartDate ?? date,
            endDate: date
        )
        updateHandler?(.success(snap))
    }
}
