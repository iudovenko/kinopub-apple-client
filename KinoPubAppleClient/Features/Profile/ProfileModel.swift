//
//  SettingsModel.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 9.08.2023.
//

import Foundation
import Observation
import KinoPubBackend
import KinoPubLogging
import OSLog

@MainActor
@Observable
class ProfileModel {
    
    private var userService: UserService
    private var errorHandler: ErrorHandler
    private var authState: AuthState
    
    public var userData: UserData = UserData.mock()
    public var loadFailed: Bool = false
    var selectedLanguage: String
    
    
    init(userService: UserService,
         errorHandler: ErrorHandler,
         authState: AuthState) {
        self.userService = userService
        self.errorHandler = errorHandler
        self.authState = authState
        self.selectedLanguage = UserDefaults.standard.string(forKey: "selectedLanguage") ?? (Locale.current.language.languageCode?.identifier ?? "en")
    }
    func fetch() {
        Task { await reload() }
    }

    /// Loads the profile once; later appearances of the screen keep what is already on screen.
    func loadIfNeeded() async {
        guard userData.skeleton ?? false else { return }
        await reload()
    }

    func reload() async {
        loadFailed = false
        #if DEBUG
        if let fixture = DesignFixtures.user() {
            userData = fixture
            return
        }
        #endif
        do {
            self.userData = try await userService.fetchUserData()
        } catch {
            // Keep already loaded data on screen, only the first load gets a retry state.
            if self.userData.skeleton ?? false {
                loadFailed = true
            } else {
                errorHandler.setError(error, retry: { [weak self] in self?.fetch() })
            }
        }
    }
    
    func logout() {
        authState.logout()
    }
}
