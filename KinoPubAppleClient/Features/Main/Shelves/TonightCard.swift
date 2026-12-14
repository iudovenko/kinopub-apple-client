//
//  TonightCard.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Compact entry of the "What to watch tonight?" picker on Main.
struct TonightCard: View {
  let content: VideoContentService
  @State private var showSheet = false

  var body: some View {
    Button { showSheet = true } label: {
      HStack(spacing: 12) {
        Image(systemName: "sparkles.tv")
          .font(.title2)
          .foregroundStyle(Color.KinoPub.accent)
        VStack(alignment: .leading, spacing: 2) {
          Text("Tonight_Card_Title").font(.subheadline.weight(.semibold))
          Text("Tonight_Card_Subtitle").font(.caption).foregroundStyle(Color.KinoPub.subtitle)
        }
        Spacer()
        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.KinoPub.subtitle)
      }
      .padding(14)
      .background(Color.KinoPub.selectionBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      .foregroundStyle(Color.KinoPub.text)
    }
    .buttonStyle(.plain)
    .padding(.horizontal, 16)
    .padding(.bottom, 12)
    .accessibilityIdentifier("main.tonight")
    .sheet(isPresented: $showSheet) {
      TonightView(content: content)
        .presentationDetents([.large])
    }
  }
}
