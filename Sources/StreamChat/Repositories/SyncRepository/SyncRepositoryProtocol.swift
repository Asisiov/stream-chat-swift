//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation

protocol SyncRepositorySyncing: AnyObject, Sendable {
    func syncLocalState(completion: @escaping @Sendable () -> Void)

    func cancelRecoveryFlow()

    func syncChannelsEvents(
        channelIds: [ChannelId],
        lastSyncAt: Date,
        isRecovery: Bool,
        completion: @escaping @Sendable (Result<[ChannelId], SyncError>) -> Void
    )
}

protocol SyncRepositoryTracking: AnyObject, Sendable {
    func startTrackingChat(_ chat: Chat)
    func stopTrackingChat(_ chat: Chat)

    func startTrackingChannelController(_ controller: ChatChannelController)
    func stopTrackingChannelController(_ controller: ChatChannelController)

    func startTrackingLivestreamController(_ controller: LivestreamChannelController)
    func stopTrackingLivestreamController(_ controller: LivestreamChannelController)

    func startTrackingLivestreamChat(_ livestreamChat: LivestreamChat)
    func stopTrackingLivestreamChat(_ livestreamChat: LivestreamChat)

    func startTrackingChannelList(_ channelList: ChannelList)
    func stopTrackingChannelList(_ channelList: ChannelList)

    func startTrackingChannelListController(_ controller: ChatChannelListController)
    func stopTrackingChannelListController(_ controller: ChatChannelListController)

    func removeAllTracked()
}

protocol OfflineRequestQueueing: AnyObject, Sendable {
    func queueOfflineRequest(endpoint: DataEndpoint)
}

typealias SyncRepositoryProtocol =
    SyncRepositorySyncing
    & SyncRepositoryTracking
    & OfflineRequestQueueing

extension SyncRepository: SyncRepositoryProtocol {}
