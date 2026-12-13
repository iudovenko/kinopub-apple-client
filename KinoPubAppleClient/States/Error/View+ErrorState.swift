//
//  View+ErrorState.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 6.08.2023.
//

import Foundation
import SwiftUI
import KinoPubUI

/// Extension for the View protocol to handle error states.
extension View {
  
  /// Shows the error message as a toast at the bottom; it hides itself after 5 seconds or on tap.
  /// - Parameter state: A binding to the error state.
  func handleError(state: Binding<ErrorHandler.State>) -> some View {
    overlay(alignment: .bottom) {
      if state.showError.wrappedValue {
        ToastContentView(text: state.error.wrappedValue ?? "")
          .padding()
          .transition(.move(edge: .bottom).combined(with: .opacity))
          .onTapGesture { state.showError.wrappedValue = false }
          .task(id: state.error.wrappedValue) {
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { state.showError.wrappedValue = false }
          }
      }
    }
    .animation(.spring(), value: state.showError.wrappedValue)
  }

}
