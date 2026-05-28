//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import Foundation

final class LegacyConnectionRepositoryAdapter: ConnectionRepositoryProtocol {
            
    var connectionId: ConnectionId? { nil }
    var connectionStatus: ConnectionStatus { .initialized }
    
    private let asyncRepository: AsyncConnectionRepositoryProtocol
    private var task: Task<Void, Never>?
    
    init(asyncRepository: AsyncConnectionRepositoryProtocol) {
        self.asyncRepository = asyncRepository
    }
    
    func initialize() {
        task?.cancel()
        task = Task { [asyncRepository] in
            guard !Task.isCancelled else { return }
            await asyncRepository.initialize()
        }
    }
    
    func connect(completion: (@Sendable ((any Error)?) -> Void)?) {
        task?.cancel()
        task = Task { [asyncRepository] in
            guard !Task.isCancelled else { return }
            
            do {
                try await asyncRepository.connect()
                completion?(nil)
            } catch {
                completion?(error)
            }
        }
    }
    
    func disconnect(source: WebSocketConnectionState.DisconnectionSource,
                    completion: @escaping @Sendable () -> Void) {
        task?.cancel()
        task = Task { [asyncRepository] in
            guard !Task.isCancelled else { return }
            
            do {
                try await asyncRepository.disconnect(source: source)
                completion()
            } catch {
                log.error("Failed to disconnect: \(error)")
                completion()
            }
        }
    }
    
    func provideConnectionId(timeout: TimeInterval,
                             completion: @escaping @Sendable (Result<ConnectionId, any Error>) -> Void) {
        task?.cancel()
        task = Task { [asyncRepository] in
            guard !Task.isCancelled else { return }
            
            do {
                let connectionId = try await asyncRepository.provideConnectionId(timeout: timeout)
                completion(.success(connectionId))
            } catch {
                completion(.failure(error))
            }
        }
    }
    
    func handleConnectionUpdate(state: WebSocketConnectionState, onExpiredToken: @escaping @Sendable () -> Void) {
        task?.cancel()
        task = Task { [asyncRepository] in
            guard !Task.isCancelled else { return }
            await asyncRepository.handleConnectionUpdate(state: state, onExpiredToken: onExpiredToken)
        }
    }
}
