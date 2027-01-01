import SwiftUI

enum TalkNPTConfig {
    static let assistantName = "TalkNPT"
    static let companyName = "BackAI"
    // Replace this with the HTTPS URL of your deployed backend before live testing.
    static let chatURL = URL(string: "https://YOUR-RENDER-SERVICE.onrender.com/api/chat")
}

struct APIMessage: Codable {
    let role: String
    let content: String
}

struct ChatRequest: Encodable {
    let messages: [APIMessage]
}

struct ChatResponse: Decodable {
    let reply: String
}

struct ChatBubble: Identifiable {
    let id = UUID()
    let isUser: Bool
    let text: String
}

@MainActor
final class ChatViewModel: ObservableObject {
    @Published var bubbles = [
        ChatBubble(isUser: false, text: "Hi, I'm TalkNPT, made by BackAI. How can I help?")
    ]
    @Published var input = ""
    @Published var isLoading = false
    @Published var errorMessage: String?

    private var history: [APIMessage] = []

    func send() async {
        let message = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, !isLoading else { return }

        input = ""
        errorMessage = nil
        bubbles.append(ChatBubble(isUser: true, text: message))
        history.append(APIMessage(role: "user", content: message))
        isLoading = true
        defer { isLoading = false }

        do {
            let reply = try await fetchReply()
            history.append(APIMessage(role: "assistant", content: reply))
            bubbles.append(ChatBubble(isUser: false, text: reply))
        } catch {
            let message = error.localizedDescription
            errorMessage = message
            bubbles.append(ChatBubble(isUser: false, text: "I couldn't get a response. (message)"))
        }
    }

    private func fetchReply() async throws -> String {
        guard let url = TalkNPTConfig.chatURL,
              !url.absoluteString.contains("YOUR-RENDER-SERVICE") else {
            throw ChatError.notConfigured
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 60
        request.httpBody = try JSONEncoder().encode(ChatRequest(messages: Array(history.suffix(20))))

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ChatError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw ChatError.server(status: http.statusCode)
        }
        let result = try JSONDecoder().decode(ChatResponse.self, from: data)
        return result.reply
    }
}

enum ChatError: LocalizedError {
    case notConfigured
    case invalidResponse
    case server(status: Int)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "The TalkNPT backend has not been connected yet."
        case .invalidResponse:
            return "The server response was invalid."
        case .server(let status):
            return "The server returned HTTP \(status)."
        }
    }
}

struct BubbleView: View {
    let bubble: ChatBubble

    var body: some View {
        HStack {
            if bubble.isUser { Spacer(minLength: 44) }
            Text(bubble.text)
                .textSelection(.enabled)
                .padding(13)
                .background(bubble.isUser ? Color.accentColor : Color(.secondarySystemBackground))
                .foregroundStyle(bubble.isUser ? Color.white : Color.primary)
                .clipShape(RoundedRectangle(cornerRadius: 17))
            if !bubble.isUser { Spacer(minLength: 44) }
        }
    }
}

struct ContentView: View {
    @StateObject private var vm = ChatViewModel()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(vm.bubbles) { bubble in
                                BubbleView(bubble: bubble).id(bubble.id)
                            }
                            if vm.isLoading {
                                HStack {
                                    ProgressView()
                                    Text("TalkNPT is thinking…")
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                }
                                .padding(.vertical, 6)
                            }
                        }
                        .padding()
                    }
                    .onChange(of: vm.bubbles.count) { _, _ in
                        if let last = vm.bubbles.last {
                            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }

                HStack(alignment: .bottom, spacing: 10) {
                    TextField("Message TalkNPT", text: $vm.input, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(1...5)
                        .submitLabel(.send)
                        .onSubmit { Task { await vm.send() } }

                    Button {
                        Task { await vm.send() }
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 30))
                    }
                    .disabled(vm.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.isLoading)
                    .accessibilityLabel("Send message")
                }
                .padding()
            }
            .navigationTitle(TalkNPTConfig.assistantName)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

@main
struct TalkNPTApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
