//
//  SeasonItemView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 10.11.2023.
//

import Foundation
import SwiftUI
import KinoPubBackend
import KinoPubUI

public struct SeasonItemView: View {
  
  private var episode: Episode
  
  init(episode: Episode) {
    self.episode = episode
  }
  
  public var body: some View {
    image
      .overlay(alignment: .bottom) {
        title
          .padding(.horizontal, 4)
          .padding(.bottom, 4)
      }
  }
  
  /// 16:9 thumbnail that fills whatever width the grid cell offers.
  var image: some View {
    Color.KinoPub.skeleton
      .aspectRatio(16.0 / 9.0, contentMode: .fit)
      .overlay {
        AsyncImage(url: URL(string: episode.thumbnail)) { phase in
          if case .success(let image) = phase {
            image.resizable().scaledToFill()
          }
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
  }
  
  var title: some View {
    Text(episode.fixedTitle)
      .padding(.vertical, 3)
      .padding(.horizontal, 6)
      .font(.caption.weight(.medium))
      .lineLimit(2)
      // Text on a dark scrim over the thumbnail: white regardless of the appearance.
      .foregroundStyle(.white)
      .background(Color.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 4, style: .continuous))

  }
  
}

