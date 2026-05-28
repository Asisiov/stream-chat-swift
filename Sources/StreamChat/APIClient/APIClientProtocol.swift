//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation

protocol APIClientProtocol: AnyObject, Sendable {
    var tokenRefresher: ((@escaping @Sendable () -> Void) -> Void)? { get set }
    var queueOfflineRequest: QueueOfflineRequestBlock? { get set }

    func request<Response: Decodable & Sendable>(
        endpoint: Endpoint<Response>,
        completion: @escaping @Sendable (Result<Response, Error>) -> Void
    )

    @discardableResult
    func request<Response: Decodable & Sendable>(
        endpoint: Endpoint<Response>
    ) async throws -> Response
}

protocol APIClientRecoveryProtocol: AnyObject, Sendable {
    func recoveryRequest<Response: Decodable & Sendable>(
        endpoint: Endpoint<Response>,
        completion: @escaping @Sendable (Result<Response, Error>) -> Void
    )

    func enterRecoveryMode()
    func exitRecoveryMode()
    func flushRequestsQueue()
}

protocol APIClientUnmanagedRequesting: AnyObject, Sendable {
    func unmanagedRequest<Response: Decodable & Sendable>(
        endpoint: Endpoint<Response>,
        completion: @escaping @Sendable (Result<Response, Error>) -> Void
    )
}

protocol APIClientAttachmentTransfering: AnyObject, Sendable {
    func downloadFile(
        _ request: URLRequest,
        to localURL: URL,
        progress: (@Sendable (Double) -> Void)?,
        completion: @escaping @Sendable (Error?) -> Void
    )

    func uploadAttachment(
        _ attachment: AnyChatMessageAttachment,
        progress: (@Sendable (Double) -> Void)?,
        completion: @escaping @Sendable (Result<UploadedAttachment, Error>) -> Void
    )
}

extension APIClient: APIClientRecoveryProtocol {}
extension APIClient: APIClientUnmanagedRequesting {}
extension APIClient: APIClientAttachmentTransfering {}
