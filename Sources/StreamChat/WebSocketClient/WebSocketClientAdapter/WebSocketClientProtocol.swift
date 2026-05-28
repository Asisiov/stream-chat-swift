//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import Combine
import Foundation

public protocol WebSocketClientProtocol: AnyObject, Sendable {
    var eventNotificationCenter: EventNotificationCenter { get }

    var connectionState: WebSocketConnectionState { get }
    var eventPublisher: AnyPublisher<Event, Never> { get }

    var connectionStateDelegate: ConnectionStateDelegate? { get set }

    var connectRequest: URLRequest? { get set }

    var onWSConnectionEstablished: (() -> Void)? { get set }
    var onConnected: (() -> Void)? { get set }

    func initialize()
    func connect()

    func disconnect(
        code: URLSessionWebSocketTask.CloseCode,
        source: WebSocketConnectionState.DisconnectionSource,
        completion: @Sendable @escaping () -> Void
    )

    func disconnect(source: WebSocketConnectionState.DisconnectionSource) async

    func publishEvent(_ event: Event)
}

extension WebSocketClient: WebSocketClientProtocol {
    public var eventPublisher: AnyPublisher<Event, Never> {
        eventSubject.eraseToAnyPublisher()
    }
}
