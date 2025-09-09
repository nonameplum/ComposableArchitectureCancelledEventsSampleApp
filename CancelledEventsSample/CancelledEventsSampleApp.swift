//
//  CancelledEventsSampleApp.swift
//  CancelledEventsSample
//
//  Created by Łukasz Śliwiński on 04/09/2025.
//

import ComposableArchitecture
import SwiftUI

@main
struct CancelledEventsSampleApp: App {
    let store = Store(initialState: TestReducer.State(useDetachedRun: true)) {
        TestReducer()
            ._printChanges()
    }

    var body: some Scene {
        WindowGroup {
            if !isTesting {
                switch store.destination {
                case .none:
                    EmptyView()

                case .destination1:
                    if let store = store.scope(state: \.destination?.destination1, action: \.destination.destination1) {
                        DestinationView1(store: store)
                    }

                case .destination2:
                    if let store = store.scope(state: \.destination?.destination2, action: \.destination.destination2) {
                        DestinationView2(store: store)
                    }
                }
            }
        }
    }
}

@Reducer
struct TestReducer {
    @Reducer(state: .equatable)
    enum Destination {
        case destination1(Destination1)
        case destination2(Destination2)
    }

    @ObservableState
    struct State: Equatable {
        @Presents var destination: Destination.State? = .destination1(.init())
        var finished = false
        var useDetachedRun = true
    }

    enum Action {
        case changeDestination
        case run
        case finished
        case destination(PresentationAction<Destination.Action>)
    }

    @Dependency(\.continuousClock) var clock

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .changeDestination:
                print("💬 .changeDestination")
                state.destination = .destination2(.init())
                return .none
            case .run:
                let operation: @Sendable (_ send: Send<Action>) async throws
                    -> Void = { send in
                        Task {
                            try await clock.sleep(for: .seconds(1))
                            print("💬 send(.changeDestination)")
                            await send(.changeDestination)
                        }

                        do {
                            try await clock.sleep(for: .seconds(2))
                            print("💬 send(.finished)")
                            await send(.finished)
                        } catch {
                            print("💬 operation error: \(error)")
                        }
                    }

                if state.useDetachedRun {
                    print("💬 .detachedRun")
                    return .detachedRun { send in
                        try await operation(send)
                    }
                } else {
                    print("💬 .run")
                    return .run { send in
                        try await operation(send)
                    }
                }
            case .destination(.presented(.destination1(.task))):
                return .none
            case .destination(.presented(.destination1(.output))):
                print("💬 .send(.run)")
                return .send(.run)
            case .destination:
                return .none
            case .finished:
                print("💬 .finished")
                state.finished = true
                return .none
            }
        }
        .ifLet(\.$destination, action: \.destination) {
            Destination.body
        }
    }
}

@Reducer
struct Destination1 {
    @ObservableState
    struct State: Equatable {}

    enum Action {
        case task
        case output
    }

    var body: some ReducerOf<Self> {
        Reduce { _, action in
            switch action {
            case .task:
                .send(.output)
            case .output:
                .none
            }
        }
    }
}

@Reducer
struct Destination2 {}

struct DestinationView1: View {
    let store: StoreOf<Destination1>

    var body: some View {
        Text("Destination 1")
            .task {
                await store.send(.task).finish()
            }
    }
}

struct DestinationView2: View {
    let store: StoreOf<Destination2>

    var body: some View {
        Text("Destination 2")
    }
}

@preconcurrency import Combine

public extension Effect {
    // Create unstructured Task to opt out from the TCA effect cancellation,
    // that happens on destination changes meanwhile of not fully finished async start manicure handling.
    static func detachedRun(
        priority: TaskPriority? = nil,
        operation: @escaping @Sendable (_ send: Send<Action>) async throws -> Void,
        catch handler: (@Sendable (_ error: any Error, _ send: Send<Action>) async -> Void)? = nil,
        fileID: StaticString = #fileID,
        filePath: StaticString = #filePath,
        line: UInt = #line,
        column: UInt = #column
    ) -> Self {
        .run(
            priority: priority,
            operation: { send in
                try await Task {
                    try await operation(send)
                }.value
            },
            catch: handler,
            fileID: fileID,
            filePath: filePath,
            line: line,
            column: column
        )
    }
}
