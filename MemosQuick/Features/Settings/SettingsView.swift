import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings

    @State private var tokenInput: String = ""
    @State private var claudeKeyInput: String = ""
    @State private var openAIKeyInput: String = ""
    @State private var connectionStatus: ConnectionStatus = .idle
    @State private var newPinnedTag: String = ""
    @State private var showPromptEditor: Bool = false

    enum ConnectionStatus {
        case idle, testing, success, failure(String)
    }

    var body: some View {
        Form {
            serverSection
            aiSection
            pinnedTagsSection
            shortcutsSection
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .padding()
        .onAppear(perform: loadSensitiveFields)
    }

    // MARK: - Serwer Memos

    private var serverSection: some View {
        Section("Serwer Memos") {
            TextField(
                "URL serwera",
                text: $settings.memosServerURL,
                prompt: Text("https://memos.example.com")
            )

            SecureField("API Token", text: $tokenInput, prompt: Text("memos.xxxx..."))
                .onSubmit { saveToken() }

            HStack {
                Button("Testuj połączenie") {
                    Task { await testConnection() }
                }
                .disabled(settings.memosServerURL.isEmpty)

                switch connectionStatus {
                case .idle: EmptyView()
                case .testing: ProgressView().controlSize(.small)
                case .success:
                    Label("Połączono pomyślnie", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green).font(.caption)
                case .failure(let msg):
                    Label(msg, systemImage: "xmark.circle.fill")
                        .foregroundStyle(.red).font(.caption)
                }
            }

            Picker("Domyślna widoczność", selection: $settings.defaultVisibility) {
                ForEach(MemoVisibility.allCases, id: \.rawValue) { visibility in
                    Text(visibility.displayName).tag(visibility.rawValue)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    // MARK: - AI (Claude / OpenAI)

    private var aiSection: some View {
        Section("Tagowanie przez AI (opcjonalnie)") {
            Toggle("Automatyczne tagowanie obrazków", isOn: $settings.autoTaggingEnabled)

            Picker("Dostawca AI", selection: $settings.aiProvider) {
                Text("Claude (Anthropic)").tag("claude")
                Text("ChatGPT (OpenAI)").tag("openai")
            }
            .pickerStyle(.segmented)
            .disabled(!settings.autoTaggingEnabled)

            if settings.aiProvider == "claude" {
                SecureField("Klucz API Anthropic", text: $claudeKeyInput, prompt: Text("sk-ant-..."))
                    .onSubmit { saveClaudeKey() }
                    .disabled(!settings.autoTaggingEnabled)

                Picker("Model Claude", selection: $settings.claudeModel) {
                    Text("claude-haiku-4-5 (szybki, tani)").tag("claude-haiku-4-5-20251001")
                    Text("claude-sonnet-4-6 (zalecany)").tag("claude-sonnet-4-6")
                    Text("claude-opus-4-6 (najlepszy)").tag("claude-opus-4-6")
                }
                .disabled(!settings.autoTaggingEnabled)
            } else {
                SecureField("Klucz API OpenAI", text: $openAIKeyInput, prompt: Text("sk-..."))
                    .onSubmit { saveOpenAIKey() }
                    .disabled(!settings.autoTaggingEnabled)

                Picker("Model OpenAI", selection: $settings.openAIModel) {
                    Text("gpt-4o-mini (szybki, tani)").tag("gpt-4o-mini")
                    Text("gpt-4o (najlepszy)").tag("gpt-4o")
                }
                .disabled(!settings.autoTaggingEnabled)
            }

            DisclosureGroup("Własny prompt tagowania", isExpanded: $showPromptEditor) {
                TextEditor(text: Binding(
                    get: { settings.taggingPrompt },
                    set: { settings.taggingPrompt = $0 }
                ))
                .font(.system(.caption, design: .monospaced))
                .frame(minHeight: 80)
                .scrollContentBackground(.hidden)

                Button("Przywróć domyślny") {
                    settings.taggingPrompt = AppSettings.defaultTaggingPrompt
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
            .disabled(!settings.autoTaggingEnabled)
        }
    }

    // MARK: - Przypięte tagi

    private var pinnedTagsSection: some View {
        Section("Przypięte tagi") {
            Text("Szybkie tagi widoczne w panelu notatki.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if !settings.pinnedTags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(settings.pinnedTags, id: \.self) { tag in
                        HStack(spacing: 4) {
                            Text("#\(tag)")
                                .font(.callout)
                                .foregroundStyle(.blue)
                            Button {
                                removePinnedTag(tag)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.blue.opacity(0.1))
                        .clipShape(Capsule())
                    }
                }
            }

            HStack {
                TextField("Nowy tag", text: $newPinnedTag, prompt: Text("np. praca"))
                    .onSubmit { addPinnedTag() }
                Button("Dodaj") { addPinnedTag() }
                    .disabled(newPinnedTag.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: - Skróty klawiszowe

    private var shortcutsSection: some View {
        Section("Skróty klawiszowe") {
            shortcutRow("Otwórz panel notatki:", "⌘ ⌥ N")
            shortcutRow("Zapisz notatkę (gdy panel otwarty):", "⌘ Return")
            shortcutRow("Wklej tekst ze schowka:", "⌘ ⌥ V")
            shortcutRow("Szybki screenshot (bez panelu):", "⌘ ⌥ S")

            Text("Skróty działają globalnie gdy aplikacja jest w menu barze.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func shortcutRow(_ label: String, _ key: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(key)
                .font(.system(.body, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.quaternary)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
    }

    // MARK: - Helpers

    private func loadSensitiveFields() {
        tokenInput = settings.memosAPIToken.isEmpty ? "" : String(repeating: "•", count: 24)
        claudeKeyInput = settings.claudeAPIKey.isEmpty ? "" : String(repeating: "•", count: 24)
        openAIKeyInput = settings.openAIApiKey.isEmpty ? "" : String(repeating: "•", count: 24)
    }

    private func saveToken() {
        if !tokenInput.isEmpty && !tokenInput.hasPrefix("•") {
            settings.memosAPIToken = tokenInput
        }
    }

    private func saveClaudeKey() {
        if !claudeKeyInput.isEmpty && !claudeKeyInput.hasPrefix("•") {
            settings.claudeAPIKey = claudeKeyInput
        }
    }

    private func saveOpenAIKey() {
        if !openAIKeyInput.isEmpty && !openAIKeyInput.hasPrefix("•") {
            settings.openAIApiKey = openAIKeyInput
        }
    }

    private func addPinnedTag() {
        let tag = newPinnedTag
            .trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            .replacingOccurrences(of: " ", with: "-")
            .lowercased()
        guard !tag.isEmpty, !settings.pinnedTags.contains(tag) else { return }
        settings.pinnedTags = settings.pinnedTags + [tag]
        newPinnedTag = ""
    }

    private func removePinnedTag(_ tag: String) {
        settings.pinnedTags = settings.pinnedTags.filter { $0 != tag }
    }

    private func testConnection() async {
        saveToken()
        connectionStatus = .testing
        do {
            try await MemosAPIClient.shared.testConnection()
            connectionStatus = .success
        } catch {
            let msg = error.localizedDescription
            connectionStatus = .failure(String(msg.prefix(80)))
        }
    }
}
