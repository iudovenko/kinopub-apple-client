import KinoPubBackend

protocol VideoContentServiceProvider {
  var contentService: VideoContentService { get set }
}
protocol UserActionsServiceProvider {
  var actionsService: UserActionsService { get set }
}
protocol DeviceServiceProvider {
  /// nil: this run must not ask the server about the device (DEBUG test runs against the real server).
  var deviceService: DeviceService? { get set }
}
