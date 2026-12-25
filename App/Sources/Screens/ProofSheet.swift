import SwiftUI

/// The server asks for something that the password does not answer, for example a code from another device.
struct ProofSheet: View {
    let proof: Session.Proof
    @State private var answers: [String]
    @FocusState private var focus: Int?

    init(proof: Session.Proof) {
        self.proof = proof
        _answers = State(initialValue: Array(repeating: "", count: proof.prompts.count))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(Array(proof.prompts.enumerated()), id: \.offset) { number, prompt in
                        VStack(alignment: .leading, spacing: 6) {
                            // The words of the server.
                            Text(verbatim: prompt.text.trimmingCharacters(in: .whitespacesAndNewlines))
                                .font(.subheadline).foregroundStyle(Color.mist)
                            Group {
                                if prompt.isSecret {
                                    SecureField("", text: $answers[number])
                                } else {
                                    TextField("", text: $answers[number])
                                }
                            }
                            .font(.machine(.body)).foregroundStyle(Color.moon)
                            .textContentType(.oneTimeCode)
                            .focused($focus, equals: number)
                            .onSubmit(send)
                        }
                    }
                } footer: {
                    Text(T("The server asks for this. It gets your answer and nobody else.")).foregroundStyle(Color.mist)
                }
                .listRowBackground(Color.card)
            }
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .screenLook(T("One more proof"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("Cancel")) { proof.answer(nil) } }
                ToolbarItem(placement: .confirmationAction) { Button(T("Send"), action: send) }
            }
            .onAppear { focus = 0 }
        }
        .tint(.glow)
        .presentationBackground(Color.night)
        .interactiveDismissDisabled()
    }

    private func send() { proof.answer(answers) }
}
