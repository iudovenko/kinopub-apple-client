//
//  NavigationLinkProvider.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 31.07.2023.
//

import Foundation
import KinoPubBackend

protocol NavigationLinkProvider {
  func link(for item: MediaItem) -> any Hashable
  func player(for item: any PlayableItem) -> any Hashable
  func trailerPlayer(for item: any PlayableItem) -> any Hashable
}

struct MainRoutesLinkProvider: NavigationLinkProvider {
  func link(for item: MediaItem) -> any Hashable {
    MainRoutes.details(item)
  }
  
  func player(for item: any PlayableItem) -> any Hashable {
    MainRoutes.player(item)
  }
  
  func trailerPlayer(for item: any PlayableItem) -> any Hashable {
    MainRoutes.trailerPlayer(item)
  }
}

struct SearchRoutesLinkProvider: NavigationLinkProvider {
  func link(for item: MediaItem) -> any Hashable {
    SearchRoutes.details(item)
  }

  func player(for item: any PlayableItem) -> any Hashable {
    SearchRoutes.player(item)
  }

  func trailerPlayer(for item: any PlayableItem) -> any Hashable {
    SearchRoutes.trailerPlayer(item)
  }
}

struct BookmarksRoutesLinkProvider: NavigationLinkProvider {
  func link(for item: MediaItem) -> any Hashable {
    BookmarksRoutes.details(item)
  }
  
  func player(for item: any PlayableItem) -> any Hashable {
    BookmarksRoutes.player(item)
  }
  
  func trailerPlayer(for item: any PlayableItem) -> any Hashable {
    BookmarksRoutes.trailerPlayer(item)
  }
}

struct ProfileRoutesLinkProvider: NavigationLinkProvider {
  func link(for item: MediaItem) -> any Hashable {
    ProfileRoutes.details(item)
  }

  func player(for item: any PlayableItem) -> any Hashable {
    ProfileRoutes.player(item)
  }

  func trailerPlayer(for item: any PlayableItem) -> any Hashable {
    ProfileRoutes.trailerPlayer(item)
  }
}
