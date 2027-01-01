import SwiftUI

enum TalkNPTConfig {
    static let assistantName = "TalkNPT"
    static let companyName = "BackAI"
    static let chatURL = URL(string: "https://talknpt-backend.onrender.com/api/chat")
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
    let error: String?
}

struct ChatBubble: Identifiable, Codable {
    var id: UUID = UUID()
    let isUser: Bool
    let text: String
}

@MainActor
final class ChatViewModel: ObservableObject {
    @Published var bubbles: [ChatBubble] = []
    @Published var input = ""
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var showSettings = false

    private var history: [APIMessage] = []
    private let storageKey = "talknpt.chat.history.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([ChatBubble].self, from: data), !saved.isEmpty {
            bubbles = saved
            history = saved.map { APIMessage(role: $0.isUser ? "user" : "assistant", content: $0.text) }
        } else {
            startWelcome()
        }
    }

    func startWelcome() {
        bubbles = [ChatBubble(isUser: false, text: "Hi, I'm TalkNPT, made by BackAI.\n\nWhat would you like to work on today?")]
        history = []
        save()
    }

    func newChat() {
        guard !isLoading else { return }
        startWelcome()
        errorMessage = nil
    }

    func send() async {
        let message = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, !isLoading else { return }
        input = ""
        errorMessage = nil
        bubbles.append(ChatBubble(isUser: true, text: message))
        history.append(APIMessage(role: "user", content: message))
        save()
        isLoading = true
        defer { isLoading = false }

        do {
            let reply = try await fetchReply()
            history.append(APIMessage(role: "assistant", content: reply))
            bubbles.append(ChatBubble(isUser: false, text: reply))
            save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(bubbles) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func fetchReply() async throws -> String {
        guard let url = TalkNPTConfig.chatURL else { throw ChatError.notConfigured }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 75
        request.httpBody = try JSONEncoder().encode(ChatRequest(messages: Array(history.suffix(20))))
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ChatError.invalidResponse }
        let decoded = try? JSONDecoder().decode(ChatResponse.self, from: data)
        guard (200...299).contains(http.statusCode) else {
            throw ChatError.server(decoded?.error ?? "The server returned HTTP \(http.statusCode).")
        }
        guard let reply = decoded?.reply, !reply.isEmpty else { throw ChatError.invalidResponse }
        return reply
    }
}

enum ChatError: LocalizedError {
    case notConfigured
    case invalidResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "The TalkNPT backend has not been connected."
        case .invalidResponse: return "TalkNPT received an invalid response. Please try again."
        case .server(let message): return message
        }
    }
}

struct TalkNPTMark: View {
    var size: CGFloat = 38
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.34, green: 0.38, blue: 0.98), Color(red: 0.20, green: 0.22, blue: 0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Text("N")
                .font(.system(size: size * 0.56, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("TalkNPT")
    }
}

struct BubbleView: View {
    let bubble: ChatBubble

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if bubble.isUser { Spacer(minLength: 42) }
            if !bubble.isUser { TalkNPTMark(size: 29) }
            VStack(alignment: .leading, spacing: 5) {
                if !bubble.isUser {
                    Text("TalkNPT")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Group {
                    if let markdown = try? AttributedString(markdown: bubble.text) {
                        Text(markdown)
                    } else {
                        Text(bubble.text)
                    }
                }
                .textSelection(.enabled)
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(bubble.isUser ? 13 : 0)
            .background(bubble.isUser ? Color.accentColor : Color.clear)
            .foregroundStyle(bubble.isUser ? .white : .primary)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            if !bubble.isUser { Spacer(minLength: 28) }
        }
        .padding(.vertical, 5)
    }
}

struct ContentView: View {
    @StateObject private var vm = ChatViewModel()
    @FocusState private var composerFocused: Bool

    private let suggestions = [
        ("sparkles", "Help me brainstorm"),
        ("globe", "What's happening today?"),
        ("pencil.line", "Write something for me")
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            if vm.bubbles.count == 1 && !vm.bubbles[0].isUser {
                                welcomePanel
                            } else {
                                ForEach(vm.bubbles) { bubble in
                                    BubbleView(bubble: bubble).id(bubble.id)
                                }
                            }
                            if vm.isLoading {
                                HStack(spacing: 10) {
                                    TalkNPTMark(size: 29)
                                    ProgressView()
                                    Text("Thinking…").font(.subheadline).foregroundStyle(.secondary)
                                    Spacer()
                                }
                                .padding(.vertical, 8)
                            }
                        }
                        .padding(.horizontal, 17)
                        .padding(.top, 20)
                        .padding(.bottom, 12)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: vm.bubbles.count) { _, _ in
                        if let last = vm.bubbles.last {
                            withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                    .onChange(of: vm.isLoading) { _, loading in
                        if !loading, let last = vm.bubbles.last {
                            withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }

                if let error = vm.errorMessage {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text(error).font(.footnote)
                        Spacer(minLength: 0)
                        Button("Dismiss") { vm.errorMessage = nil }.font(.footnote.weight(.semibold))
                    }
                    .padding(.horizontal, 15)
                    .padding(.vertical, 9)
                    .background(Color.orange.opacity(0.10))
                }

                composer
            }
            .background(Color(.systemBackground))
            .navigationTitle("TalkNPT")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 7) {
                        TalkNPTMark(size: 27)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("TalkNPT").font(.subheadline.weight(.semibold))
                            Text("by BackAI").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { vm.newChat() } label: {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 18, weight: .medium))
                    }
                    .disabled(vm.isLoading)
                    .accessibilityLabel("New chat")
                }
            }
        }
        .tint(Color(red: 0.35, green: 0.39, blue: 0.98))
    }

    private var welcomePanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            TalkNPTMark(size: 54)
            VStack(alignment: .leading, spacing: 7) {
                Text("How can I help?")
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                Text("Ask anything, explore ideas or get things done with TalkNPT.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 9) {
                ForEach(suggestions, id: \.1) { item in
                    Button {
                        vm.input = item.1
                        composerFocused = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: item.0).frame(width: 22)
                            Text(item.1)
                            Spacer()
                            Image(systemName: "arrow.up.left").font(.caption).foregroundStyle(.tertiary)
                        }
                        .font(.subheadline.weight(.medium))
                        .padding(14)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 48)
        .padding(.bottom, 20)
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Message TalkNPT", text: $vm.input, axis: .vertical)
                .focused($composerFocused)
                .lineLimit(1...5)
                .submitLabel(.send)
                .onSubmit { Task { await vm.send() } }
                .padding(.horizontal, 15)
                .padding(.vertical, 12)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))

            Button {
                composerFocused = false
                Task { await vm.send() }
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 45, height: 45)
                    .background(vm.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.isLoading ? Color.gray.opacity(0.45) : Color.accentColor)
                    .clipShape(Circle())
            }
            .disabled(vm.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.isLoading)
            .accessibilityLabel("Send message")
        }
        .padding(.horizontal, 13)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.bar)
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
