//
//  WindowSettings.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 28.10.2023.
//

import Foundation
import SwiftUI

#if os(macOS)

/// A class that manages the window settings, including the "always on top" feature.
class WindowSettings: ObservableObject {
    @Published var alwaysOnTop = UserDefaults.standard.bool(forKey: "alwaysOnTop") {
        didSet {
            UserDefaults.standard.set(alwaysOnTop, forKey: "alwaysOnTop")
            updateWindowLevel()
        }
    }
    
    /// «Поверх всех окон» applies to player windows only (docs/specs/mac.md §5), never to the main window.
    func updateWindowLevel() {
        DispatchQueue.main.async { [alwaysOnTop] in
            NSApp.windows
                .filter { $0.identifier?.rawValue.hasPrefix("player") == true }
                .forEach { $0.level = alwaysOnTop ? .floating : .normal }
        }
    }
}
#endif
