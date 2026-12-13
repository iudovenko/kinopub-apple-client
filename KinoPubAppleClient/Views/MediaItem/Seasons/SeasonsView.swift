//
//  SeasonsView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 4.11.2023.
//

import Foundation
import SwiftUI
import KinoPubUI
import KinoPubBackend

struct SeasonsView: View {
  @StateObject private var model: SeasonsModel

  init(model: @autoclosure @escaping () -> SeasonsModel) {
    _model = StateObject(wrappedValue: model())
  }

  var body: some View {
    VStack {
      listView
    }
    .navigationTitle("Seasons")
    .background(Color.KinoPub.background)
  }

  var listView: some View {
    List(model.seasons) { season in
      NavigationLink(value: model.linkProvider.season(for: season)) {
        HStack {
          VStack(alignment: .leading, spacing: 2) {
            Text(season.fixedTitle)
              .font(.headline)
            Text("Seasons_Episodes \(season.episodes.count)")
              .font(.subheadline)
              .foregroundStyle(Color.KinoPub.subtitle)
            let watched = season.episodes.filter { $0.watching.status == 1 }.count
            if watched > 0 {
              Text("Seasons_WatchedOf \(watched) \(season.episodes.count)")
                .font(.caption)
                .foregroundStyle(Color.KinoPub.subtitle)
            }
          }
        }
        .padding(.vertical, 4)
      }
    }
    .scrollContentBackground(.hidden)
  }
}
