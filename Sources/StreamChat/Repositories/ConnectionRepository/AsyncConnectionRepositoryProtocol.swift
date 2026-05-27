//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import Foundation

protocol AsyncConnectionRepositoryProtocol: Actor {
    // TODO: connectionId and connectionStatus changed to AsyncStream<ConnectionId?> and AsyncStream<ConnectionStatus>
    var connectionId: ConnectionId? { get }
    var connectionStatus: ConnectionStatus { get }

    func initialize() async

    func connect() async throws

    func disconnect(source: WebSocketConnectionState.DisconnectionSource) async

    func provideConnectionId(timeout: TimeInterval) async throws -> ConnectionId

    func handleConnectionUpdate(
        state: WebSocketConnectionState,
        onExpiredToken: @Sendable @escaping () async -> Void
    ) async
}

actor AsyncConnectionRepository: AsyncConnectionRepositoryProtocol {
    let connectionId: ConnectionId?
    let connectionStatus: ConnectionStatus
    
    init(connectionId: ConnectionId? = nil, connectionStatus: ConnectionStatus = .initialized) {
        self.connectionId = connectionId
        self.connectionStatus = connectionStatus
    }
    
    func initialize() async {
        
    }
    
    func connect() async throws {
        
    }
    
    func disconnect(source: StreamCore.WebSocketConnectionState.DisconnectionSource) async {
        
    }
    
    func provideConnectionId(timeout: TimeInterval) async throws -> ConnectionId {
        return ""
    }
    
    func handleConnectionUpdate(state: StreamCore.WebSocketConnectionState,
                                onExpiredToken: @escaping @Sendable () async -> Void) async {
        
    }
}
