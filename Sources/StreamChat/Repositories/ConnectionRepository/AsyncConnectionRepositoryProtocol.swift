//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import Foundation

protocol AsyncConnectionRepositoryProtocol: Sendable {

    func initialize() async

    func connect() async throws

    func disconnect(source: WebSocketConnectionState.DisconnectionSource) async throws

    func provideConnectionId(timeout: TimeInterval) async throws -> ConnectionId

    func handleConnectionUpdate(
        state: WebSocketConnectionState,
        onExpiredToken: @Sendable @escaping () async -> Void
    ) async
    
    /// Updates the WebSocket endpoint to use the passed token and user information for the connection
    func updateWebSocketEndpoint(with token: Token, userInfo: UserInfo?) async
    
    /// Updates the WebSocket endpoint to use the passed user id
    func updateWebSocketEndpoint(with currentUserId: UserId) async
}

actor AsyncConnectionRepository: AsyncConnectionRepositoryProtocol {
    
    private enum ConnectionPhase: Equatable {
        case undefined
        case initialized
        case connecting
        case connected(ConnectionId)
        case disconnecting
        case disconnected
    }
    
    // MARK: - Services
    
    private let webSocketClient: WebSocketClientProtocol
    private let syncRepository: SyncRepositoryProtocol
    private let apiClient: APIClientRecoveryProtocol
    
    // MARK: - Private states
    
    private var connectionStatus: ConnectionStatus
    private let webSocketEncoder: RequestEncoder?
    private let isClientInActiveMode: Bool
    private var phase: ConnectionPhase = .undefined
    
    private let webSocketConnectEndpoint = AllocatedUnfairLock<Endpoint<EmptyResponse>?>(nil)
    
    private struct ConnectionIdWaiter {
        let continuation: CheckedContinuation<ConnectionId, Error>
        let timeoutTask: Task<Void, Never>
    }

    private var connectionIdWaiters: [String: ConnectionIdWaiter] = [:]
    
    init(connectionStatus: ConnectionStatus = .initialized,
         isClientInActiveMode: Bool,
         webSocketClient: WebSocketClientProtocol,
         webSocketEncoder: RequestEncoder?,
         syncRepository: SyncRepositoryProtocol,
         apiClient: APIClientRecoveryProtocol) {
        self.connectionStatus = connectionStatus
        
        self.isClientInActiveMode = isClientInActiveMode
        
        self.webSocketClient = webSocketClient
        self.webSocketEncoder = webSocketEncoder
        self.syncRepository = syncRepository
        self.apiClient = apiClient
    }
    
    // MARK: - AsyncConnectionRepositoryProtocol
    
    func initialize() async {
        guard phase == .undefined else {
            return
        }
        
        webSocketClient.initialize()
        phase = .initialized
    }
    
    func connect() async throws {
        guard isClientInActiveMode else {
            throw ClientError.ClientIsNotInActiveMode()
        }

        switch phase {
        case .connected:
            return

        case .connecting:
            _ = try await provideConnectionId(timeout: 10)
            return

        case .initialized, .disconnected:
            break

        case .undefined, .disconnecting:
            throw ClientError.ConnectionNotEstablished()
        }

        let request = try makeWebSocketConnectURLRequest()

        phase = .connecting
        webSocketClient.connectRequest = request
        webSocketClient.connect()

        do {
            let _ = try await provideConnectionId(timeout: 10)
        } catch {
            if phase == .connecting {
                phase = .disconnected
            }
            throw error
        }
    }
    
    func disconnect(source: StreamCore.WebSocketConnectionState.DisconnectionSource) async throws {
        guard isClientInActiveMode else {
            log.error(ClientError.ClientIsNotInActiveMode().localizedDescription)
            throw ClientError.ClientIsNotInActiveMode()
        }
        
        switch phase {
        case .undefined, .initialized, .disconnecting, .disconnected:
            return
        case .connected(_), .connecting:
            phase = .disconnecting
            await startDisconnect(source: source)
        }
    }
    
    func provideConnectionId(timeout: TimeInterval) async throws -> ConnectionId {
        guard isClientInActiveMode else {
            throw ClientError.ClientIsNotInActiveMode()
        }
        
        switch phase {
        case let .connected(connectionId):
            return connectionId
            
        case .connecting:
            return try await waitForConnectionId(timeout: timeout)
            
        case .initialized, .undefined, .disconnected, .disconnecting:
            throw ClientError.ConnectionNotEstablished()
        }
    }
    
    func handleConnectionUpdate(state: StreamCore.WebSocketConnectionState,
                                onExpiredToken: @escaping @Sendable () async -> Void) async {
        let event = ConnectionStatusUpdated(webSocketConnectionState: state)
        if event.connectionStatus != connectionStatus {
            // Publish Connection event with the new state
            webSocketClient.publishEvent(event)
        }
        
        connectionStatus = .init(webSocketConnectionState: state)
        var isTokenExpiredError = false
        
        switch state {
        case let .connected(healthCheckInfo: healthCheckInfo):
            guard let connectionId = healthCheckInfo.connectionId else {
                phase = .disconnected
                completeConnectionIdWaiters(
                    with: .failure(ClientError.ConnectionNotEstablished())
                )
                return
            }
            
            phase = .connected(connectionId)
            syncRepository.syncLocalState {
                log.info("Local state sync completed", subsystems: .offlineSupport)
            }
        case let .disconnected(source) where source.serverError?.isTokenExpiredError == true:
            isTokenExpiredError = true
            connectionStatus = .init(webSocketConnectionState: state)
            phase = .disconnected
            await onExpiredToken()
        case .disconnected:
            phase = .disconnected
        case .initialized, .authenticating:
            phase = .initialized
        case .connecting:
            phase = .connecting
        case .disconnecting(_):
            phase = .disconnecting
        @unknown default:
            phase = .initialized
        }

        switch phase {
        case .connected(let connectionId):
            completeConnectionIdWaiters(with: .success(connectionId))
        case .disconnected:
            guard !isTokenExpiredError else {
                return
            }
            completeConnectionIdWaiters(with: .failure(ClientError.ConnectionNotEstablished()))
        default:
            return
        }
    }
    
    /// Updates the WebSocket endpoint to use the passed token and user information for the connection
    func updateWebSocketEndpoint(with token: Token, userInfo: UserInfo?) async {
        webSocketConnectEndpoint.value = .webSocketConnect(userInfo: userInfo ?? .init(id: token.userId))
    }
    
    /// Updates the WebSocket endpoint to use the passed user id
    func updateWebSocketEndpoint(with currentUserId: UserId) async {
        webSocketConnectEndpoint.value = .webSocketConnect(userInfo: UserInfo(id: currentUserId))
    }
    
    // MARK: - Private
    
    private func makeWebSocketConnectURLRequest() throws -> URLRequest {
        guard let webSocketEncoder else {
            throw ClientError.MissingWebSocketEncoder()
        }

        guard let webSocketConnectEndpoint = webSocketConnectEndpoint.value else {
            throw ClientError.MissingWebSocketEndpoint()
        }

        return try webSocketEncoder.encodeRequest(for: webSocketConnectEndpoint)
    }
    
    private func completeConnectionIdWaiters(with result: Result<ConnectionId, Error>) {
        let waiters = connectionIdWaiters
        connectionIdWaiters.removeAll()

        for waiter in waiters.values {
            waiter.timeoutTask.cancel()
            waiter.continuation.resume(with: result)
        }
    }
    
    private func waitForConnectionId(timeout: TimeInterval) async throws -> ConnectionId {
        try Task.checkCancellation()

        let token = ConnectionId.newUniqueId
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }

                let timeoutTask = Task { [weak self] in
                    do {
                        try await Task.sleep(
                            nanoseconds: UInt64(timeout * 1_000_000_000)
                        )
                    } catch {
                        return
                    }

                    await self?.failConnectionIdWaiter(
                        token: token,
                        error: ClientError.ConnectionNotEstablished()
                    )
                }

                connectionIdWaiters[token] = ConnectionIdWaiter(
                    continuation: continuation,
                    timeoutTask: timeoutTask
                )
            }
        } onCancel: {
            Task {
                await self.cancelConnectionIdWaiter(token: token)
            }
        }
    }
    
    private func failConnectionIdWaiter(token: String, error: Error) {
        guard let waiter = connectionIdWaiters.removeValue(forKey: token) else {
            return
        }

        waiter.timeoutTask.cancel()
        waiter.continuation.resume(throwing: error)
    }

    private func cancelConnectionIdWaiter(token: String) {
        guard let waiter = connectionIdWaiters.removeValue(forKey: token) else {
            return
        }

        waiter.timeoutTask.cancel()
        waiter.continuation.resume(throwing: CancellationError())
    }
    
    private func startDisconnect(source: WebSocketConnectionState.DisconnectionSource) async {
        completeConnectionIdWaiters(
            with: .failure(ClientError.ConnectionNotEstablished())
        )
        
        apiClient.flushRequestsQueue()
        syncRepository.cancelRecoveryFlow()
        
        await webSocketClient.disconnect(source: source)
    }
}
