import AuthenticationServices
import SippetCore
import SwiftUI

struct SignInScreen: View {
    let model: AppModel
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Environment(\.openURL) private var openURL
    @State private var isSigningIn = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "fork.knife")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Sippet").font(.largeTitle.bold())
            Text("Your recipes, offline in the kitchen.")
                .foregroundStyle(.secondary)
            Spacer()
            if model.isAccountDeleted {
                Label("Your account is deleted.", systemImage: "checkmark.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if let error {
                Text(error).font(.callout).foregroundStyle(.red).multilineTextAlignment(.center)
            }
            Button {
                Task { await signIn() }
            } label: {
                Group {
                    if isSigningIn { ProgressView() } else { Text("Sign in with passkey") }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isSigningIn)
            // Sippet is by invitation (account rule 7): anyone can look around in sample recipes first.
            Button {
                model.lookAround()
            } label: {
                Text("Look around").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            Text("Sippet is by invitation. Look around in sample recipes and see Claude at work.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Privacy") { openURL(AppConfig.privacyURL) }
                .font(.footnote)
        }
        .padding(24)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
    }

    private func signIn() async {
        isSigningIn = true
        error = nil
        defer { isSigningIn = false }
        do {
            let attempt = try await model.beginSignIn()
            let callback = try await webAuthenticationSession.authenticate(
                using: attempt.url, callback: .customScheme(AppConfig.callbackScheme),
                preferredBrowserSession: .shared, additionalHeaderFields: [:])
            try await model.finishSignIn(attempt, callback: callback)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return
        } catch let failure {
            error = String(localized: "Sign-in failed. Try again.")
            #if DEBUG
            error? += "\n\(AppConfig.serverURL.absoluteString): \(failure.localizedDescription)"
            #endif
        }
    }
}
