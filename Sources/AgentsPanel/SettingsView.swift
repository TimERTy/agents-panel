import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let onSave: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                GeneralSettingsSection()

                Divider()

                Text("Claude Code (~/.claude) and Codex (~/.codex/sessions) are detected automatically from local session logs — nothing to configure. Agents you don't use simply don't appear.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                LiteLLMSettingsSection(onSave: onSave)

                Divider()

                FireworksSettingsSection(onSave: onSave)
            }
            .padding(20)
        }
        .frame(width: 360, height: 480)
    }
}

private struct GeneralSettingsSection: View {
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("General")
                .font(.system(size: 14, weight: .semibold))

            Toggle("Launch at Login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { newValue in
                    do {
                        if newValue {
                            try SMAppService.mainApp.register()
                        } else {
                            try SMAppService.mainApp.unregister()
                        }
                        errorMessage = nil
                    } catch {
                        errorMessage = error.localizedDescription
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
            }

            Text("Only works when running as AgentsPanel.app (built via scripts/build-app.sh), not the raw debug binary.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct LiteLLMSettingsSection: View {
    @State private var baseURLString: String
    @State private var apiKey: String
    @State private var statusMessage: String?
    @State private var statusIsError = false
    @State private var isTesting = false

    let onSave: () -> Void

    init(onSave: @escaping () -> Void) {
        self.onSave = onSave
        _baseURLString = State(initialValue: LiteLLMCredentialsStore.baseURL?.absoluteString ?? "")
        _apiKey = State(initialValue: LiteLLMCredentialsStore.apiKey ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("LiteLLM Proxy")
                .font(.system(size: 14, weight: .semibold))

            Text("Self-hosted LiteLLM proxy, using a virtual key.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 4) {
                Text("Proxy base URL")
                    .font(.system(size: 11, weight: .medium))
                TextField("http://localhost:4000", text: $baseURLString)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Virtual key")
                    .font(.system(size: 11, weight: .medium))
                SecureField("sk-...", text: $apiKey)
                    .textFieldStyle(.roundedBorder)
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(statusIsError ? .red : .green)
            }

            HStack {
                Button("Clear") {
                    LiteLLMCredentialsStore.clear()
                    baseURLString = ""
                    apiKey = ""
                    statusMessage = "Cleared."
                    statusIsError = false
                    onSave()
                }
                Spacer()
                Button("Test") { testConnection() }
                    .disabled(isTesting || baseURLString.isEmpty || apiKey.isEmpty)
                Button("Save") { save() }
                    .disabled(baseURLString.isEmpty || apiKey.isEmpty)
            }
        }
    }

    private func save() {
        guard let url = URL(string: baseURLString) else {
            statusMessage = "Invalid URL."
            statusIsError = true
            return
        }
        LiteLLMCredentialsStore.baseURL = url
        LiteLLMCredentialsStore.apiKey = apiKey
        statusMessage = "Saved."
        statusIsError = false
        onSave()
    }

    private func testConnection() {
        guard let url = URL(string: baseURLString) else {
            statusMessage = "Invalid URL."
            statusIsError = true
            return
        }
        isTesting = true
        statusMessage = "Testing…"
        statusIsError = false
        let key = apiKey
        Task {
            do {
                _ = try await LiteLLMClient.fetchDailyActivity(baseURL: url, apiKey: key, days: 1)
                statusMessage = "Connection OK."
                statusIsError = false
            } catch {
                statusMessage = error.localizedDescription
                statusIsError = true
            }
            isTesting = false
        }
    }
}

private struct FireworksSettingsSection: View {
    @State private var accountId: String
    @State private var apiKey: String
    @State private var statusMessage: String?
    @State private var statusIsError = false
    @State private var isTesting = false

    let onSave: () -> Void

    init(onSave: @escaping () -> Void) {
        self.onSave = onSave
        _accountId = State(initialValue: FireworksCredentialsStore.accountId ?? "")
        _apiKey = State(initialValue: FireworksCredentialsStore.apiKey ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Fireworks AI")
                .font(.system(size: 14, weight: .semibold))

            Text("Their billing API schema is only partially documented, so this is best-effort — token usage only, no balance.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 4) {
                Text("Account ID")
                    .font(.system(size: 11, weight: .medium))
                TextField("my-account", text: $accountId)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("API key")
                    .font(.system(size: 11, weight: .medium))
                SecureField("fw_...", text: $apiKey)
                    .textFieldStyle(.roundedBorder)
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(statusIsError ? .red : .green)
            }

            HStack {
                Button("Clear") {
                    FireworksCredentialsStore.clear()
                    accountId = ""
                    apiKey = ""
                    statusMessage = "Cleared."
                    statusIsError = false
                    onSave()
                }
                Spacer()
                Button("Test") { testConnection() }
                    .disabled(isTesting || accountId.isEmpty || apiKey.isEmpty)
                Button("Save") { save() }
                    .disabled(accountId.isEmpty || apiKey.isEmpty)
            }
        }
    }

    private func save() {
        FireworksCredentialsStore.accountId = accountId
        FireworksCredentialsStore.apiKey = apiKey
        statusMessage = "Saved."
        statusIsError = false
        onSave()
    }

    private func testConnection() {
        isTesting = true
        statusMessage = "Testing…"
        statusIsError = false
        let account = accountId
        let key = apiKey
        Task {
            do {
                _ = try await FireworksClient.fetchDailyModelUsage(accountId: account, apiKey: key, days: 1)
                statusMessage = "Connection OK."
                statusIsError = false
            } catch {
                statusMessage = error.localizedDescription
                statusIsError = true
            }
            isTesting = false
        }
    }
}
