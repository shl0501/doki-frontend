//
//  dokilabsApp.swift
//  dokilabs
//
//  Created by 이상현 on 6/22/26.
//

import GoogleSignIn
import SwiftUI

@main
struct dokilabsApp: App {
    @State private var authManager = AuthManager()

    init() {
        GoogleAuthService.configure()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if authManager.isAuthenticated {
                    ContentView()
                } else {
                    LoginView()
                }
            }
            .environment(authManager)
            .onOpenURL { url in
                GIDSignIn.sharedInstance.handle(url)
            }
            .task {
                authManager.bootstrap()
            }
        }
    }
}
