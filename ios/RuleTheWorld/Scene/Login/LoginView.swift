import AuthenticationServices
import Knit
import SwiftUI

struct LoginView: View {
    @State var model: LoginViewModel

    var body: some View {
        VStack(spacing: 24) {
            title
            formPanel
            Spacer()
        }
        .padding()
        .contentShape(Rectangle())
        .background {
            background
        }
    }

    private var title: some View {
        VStack(spacing: -10) {
            Image("HexOwned")
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)

            DecorativeText("RULE THE", fontSize: 48)
            DecorativeText("WORLD", fontSize: 52)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rule the World")
        .accessibilityAddTraits(.isHeader)
    }

    private var formPanel: some View {
        ParchmentPanel {
            VStack(spacing: 16) {
                inputFields
                errorMessage
                submitButton
                socialDivider
                socialButtons
                modeToggleButton
            }
        }
        .overlay(alignment: .topTrailing) {
            Image("mascot-half")
                .resizable()
                .scaledToFit()
                .frame(height: 120)
                .background(alignment: .bottom) {
                    Circle()
                        .fill(.black.opacity(0.35))
                        .frame(width: 64, height: 64)
                        .blur(radius: 12)
                        .offset(y: 8)
                }
                .offset(x: 16, y: -84)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .padding(.top, 20)
    }

    private var inputFields: some View {
        VStack(spacing: 12) {
            if model.isSignUpMode {
                TextField("Name", text: $model.name, prompt: fieldPrompt("Name"))
                    .textContentType(.name)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .textFieldStyle(ParchmentTextFieldStyle(symbol: "person.fill"))
            }

            TextField("Email", text: $model.email, prompt: fieldPrompt("Email"))
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(ParchmentTextFieldStyle(symbol: "envelope.fill"))

            SecureField(
                "Password", text: $model.password,
                prompt: fieldPrompt("Password")
            )
            .textContentType(model.isSignUpMode ? .newPassword : .password)
            .textFieldStyle(ParchmentTextFieldStyle(symbol: "key.fill"))
        }
    }

    private func fieldPrompt(_ title: String) -> Text {
        Text(title)
            .fontWeight(.semibold)
            .foregroundStyle(Color(red: 0.35, green: 0.22, blue: 0.13))
    }

    @ViewBuilder
    private var errorMessage: some View {
        if let errorMessage = model.errorMessage {
            Text(errorMessage)
                .font(.callout)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
        }
    }

    private var submitButton: some View {
        Button {
            Task { await model.submit() }
        } label: {
            if model.isLoading {
                ProgressView()
            } else {
                Text(model.submitTitle)
            }
        }
        .buttonStyle(GoldButtonStyle(fillsWidth: true))
        .disabled(!model.canSubmit || model.isLoading)
    }

    private var socialDivider: some View {
        HStack(spacing: 12) {
            dividerLine
            Text("or")
                .font(.callout)
                .fontWeight(.semibold)
                .foregroundStyle(Color(red: 0.35, green: 0.22, blue: 0.13))
            dividerLine
        }
    }

    private var dividerLine: some View {
        Rectangle()
            .fill(Color(red: 0.35, green: 0.22, blue: 0.13).opacity(0.3))
            .frame(height: 1)
    }

    /// Circular provider buttons; Apple sign-in joins this row later.
    private var socialButtons: some View {
        HStack(spacing: 16) {
            Button {
                Task { await model.signInWithGoogle() }
            } label: {
                Image("GoogleLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 30)
            }
            .buttonStyle(SocialSignInButtonStyle())
            .accessibilityLabel("Sign in with Google")
            .disabled(model.isLoading)

            AppleSignInControl {
                Task { await model.signInWithApple() }
            }
            .frame(minWidth: 180, maxWidth: .infinity)
            .frame(height: 48)
            .disabled(model.isLoading)
        }
    }

    private var modeToggleButton: some View {
        Button(model.modeToggleTitle) {
            model.toggleMode()
        }
        .buttonStyle(ParchmentButtonStyle())
    }

    private var background: some View {
        GeometryReader { geometry in
            Image("LoginBackground")
                .resizable()
                .scaledToFill()
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
                .accessibilityHidden(true)
        }
        .ignoresSafeArea()
    }
}

private struct AppleSignInControl: UIViewRepresentable {
    @Environment(\.isEnabled) private var isEnabled
    let action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: .signIn, style: .black)
        button.cornerRadius = 8
        button.addTarget(context.coordinator, action: #selector(Coordinator.signIn), for: .touchUpInside)
        return button
    }

    func updateUIView(_ button: ASAuthorizationAppleIDButton, context: Context) {
        context.coordinator.action = action
        button.isEnabled = isEnabled
    }

    final class Coordinator: NSObject {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func signIn() { action() }
    }
}

#Preview {
    let assembler = RuleTheWorldAssembly.testing()
    LoginView(model: assembler.resolver.loginViewModel())
}
