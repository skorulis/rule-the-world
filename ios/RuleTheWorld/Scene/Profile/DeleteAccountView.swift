import SwiftUI

struct DeleteAccountView: View {
    @State var model: DeleteAccountViewModel

    var body: some View {
        StandardListLayout("Delete account") {
            Section {
                TitledParchmentPanel("Permanent deletion") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Deleting your account removes every trace of you from the server: "
                             + "your profile, tiles, territories, ranks, and coins. This cannot be undone.")
                            .font(.callout)
                        Text("You can sign up again with the same email, but you will start from nothing.")
                            .font(.callout)
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            Section {
                Text("Type \"delete\" in the field below to confirm.")
                    .font(.callout)
                    .foregroundStyle(Color(red: 0.25, green: 0.12, blue: 0.04))
                    .frame(maxWidth: .infinity, alignment: .center)
                TextField("delete", text: $model.confirmation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(ParchmentTextFieldStyle(symbol: "exclamationmark.triangle.fill"))
                    .accessibilityLabel("Type delete to confirm")
                if let errorMessage = model.errorMessage {
                    Text(errorMessage)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                Button {
                    Task { await model.deleteAccount() }
                } label: {
                    if model.isDeleting {
                        ProgressView()
                    } else {
                        Text("Delete account")
                    }
                }
                .buttonStyle(GoldButtonStyle(fillsWidth: true))
                .disabled(!model.canDelete || model.isDeleting)
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
    }
}
