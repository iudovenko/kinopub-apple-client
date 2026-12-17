
//
//  BestVideoQualityFinder.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 11.08.2023.
//

import Foundation
#if os(iOS) || os(tvOS)
import UIKit
#endif
import KinoPubBackend

struct BestVideoQualityFinder {
  
  #if os(iOS) || os(tvOS)
  /// The longer side of the screen in points; the video height is compared against it.
  private static var deviceCapabilitySize: CGFloat {
    let screen = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.screen
    let bounds = screen?.bounds ?? CGRect(x: 0, y: 0, width: 1920, height: 1080)
    return max(bounds.width, bounds.height)
  }
  #endif
  
  private static func isConnectionGood() -> Bool {
    NetworkMonitor.isOnUnmeteredNetwork
  }
  
  static func findBestURL(for files: [FileInfo]) -> String {
    var bestURL: String = files.last?.url.hls4 ?? ""
    var closestResolutionDifference = Int.max
    
#if os(macOS)
    bestURL = files.first?.url.hls4 ?? ""
#endif
    
    #if os(iOS) || os(tvOS)
    guard isConnectionGood() else {
      return bestURL
    }
    
    for fileInfo in files {
      let resolutionDifference = abs(fileInfo.resolution - Int(deviceCapabilitySize))
      
      if fileInfo.resolution <= Int(deviceCapabilitySize) && resolutionDifference < closestResolutionDifference {
        bestURL = fileInfo.url.hls4
        closestResolutionDifference = resolutionDifference
      }
    }
    #endif
    
    return bestURL
  }
}
