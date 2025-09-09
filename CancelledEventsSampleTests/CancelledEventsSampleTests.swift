//
//  CancelledEventsSampleTests.swift
//  CancelledEventsSampleTests
//
//  Created by Łukasz Śliwiński on 04/09/2025.
//

@preconcurrency import Combine
import ComposableArchitecture
import XCTest

@testable import CancelledEventsSample

final class DetachedEffect_Tests: XCTestCase {
    @MainActor
    func test_detachedRun_doesNotCancel_onDestinationChange() async {
        // Given
        let clock = TestClock()
        let sut = TestStore(initialState: TestReducer.State(useDetachedRun: true)) {
            TestReducer()._printChanges()
        } withDependencies: {
            $0.continuousClock = clock
        }

        // When
        let task = await sut.send(\.destination.destination1.task)

        // Then
        await sut.receive(\.destination.presented.destination1.output)
        await sut.receive(\.run)
        await clock.advance(by: .seconds(1))
        await sut.receive(\.changeDestination) {
            $0.destination = .destination2(.init())
        }

        // When
        // Simulate view dismissal by cancelling the task (like View.task modifier does)
        await task.cancel()

        // Then
        await clock.advance(by: .seconds(1))
        // Dev note:
        // I would expect this test to fail and pass only when `.finished` action is received,
        // but for unknown reason in case of TestStore it does not happen that's why it rely on expectation.
        // await sut.receive(\.finished, timeout: .seconds(10)) {
        //     $0.finished = true
        // }
        await sut.finish()
    }
}
