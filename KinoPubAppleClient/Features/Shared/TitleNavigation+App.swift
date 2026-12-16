//
//  TitleNavigation+App.swift
//  KinoPubAppleClient
//

import KinoPubUI

extension NavigationState {
  /// «Открыть страницу» / «Выбрать серию» of every card (`TitleActions`): pushed onto the selected tab's stack.
  var titleNavigation: TitleNavigation {
    TitleNavigation(openPage: { [weak self] in self?.push($0.item.map { .details($0) } ?? .detailsById($0.id)) },
                    chooseEpisode: { [weak self] in self?.push(.episodes($0.id)) })
  }
}
