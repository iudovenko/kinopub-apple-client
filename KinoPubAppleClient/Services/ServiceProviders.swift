import KinoPubBackend

protocol VideoContentServiceProvider {
  var contentService: VideoContentService { get set }
}
protocol UserActionsServiceProvider {
  var actionsService: UserActionsService { get set }
}
