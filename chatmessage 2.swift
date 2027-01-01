import Foundation

struct ChatMessage: Codable {
    let role: String
    let content: String
}

struct ChatRequest: Encodable {
    let model: String
    let messages: [ChatMessage]
}

struct ChatResponse: Decodable {
    struct Choice: Decodable {
        let message: ChatMessage
    }
    let choices: [Choice]
}

final class TalkNPTAssistant {
    static let assistantName = "TalkNPT"
    static let companyName = "BackAI"

    private(set) var history: [ChatMessage] = [
        ChatMessage(
            role: "system",
            content: "You are TalkNPT, a friendly and helpful AI assistant made by BackAI."
        )
    ]

    private let apiKey: String?
    private let endpoint: URL
    private let model: String

    init(apiKey: String?, endpoint: URL, model: String = "gpt-4o-mini") {
        self.apiKey = apiKey
        self.endpoint = endpoint
        self.model = model
    }

    func send(_ text: String) -> String {
        history.append(ChatMessage(role: "user", content: text))

        let reply: String
        if apiKey == nil {
            reply = offlineReply(for: text)
        } else {
            reply = remoteReply() ?? "Sorry, the request failed. Please try again."
        }

        history.append(ChatMessage(role: "assistant", content: reply))
        return reply
    }

    private func offlineReply(for text: String) -> String {
        "[Offline demo] TalkNPT received: \"\(text)\". Set BACKAI_API_KEY to enable live AI answers."
    }

    private func remoteReply() -> String? {
        guard let apiKey = apiKey else { return nil }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        do {
            request.httpBody = try JSONEncoder().encode(ChatRequest(model: model, messages: history))
        } catch {
            return nil
        }

        let semaphore = DispatchSemaphore(value: 0)
        var result: String?

        URLSession.shared.dataTask(with: request) { data, _, error in
            defer { semaphore.signal() }
            guard error == nil, let data = data,
                  let decoded = try? JSONDecoder().decode(ChatResponse.self, from: data),
                  let content = decoded.choices.first?.message.content else {
                return
            }
            result = content.trimmingCharacters(in: .whitespacesAndNewlines)
        }.resume()

        semaphore.wait()
        return result
    }
}

// MARK: - Entry point

let environment = ProcessInfo.processInfo.environment
let apiKey = environment["BACKAI_API_KEY"]
let endpointString = environment["BACKAI_API_URL"] ?? "https://api.openai.com/v1/chat/completions"
let endpoint = URL(string: endpointString) ?? URL(string: "https://api.openai.com/v1/chat/completions")!

let assistant = TalkNPTAssistant(apiKey: apiKey, endpoint: endpoint)

print("=== \(TalkNPTAssistant.assistantName) by \(TalkNPTAssistant.companyName) ===")
print(apiKey == nil ? "Mode: offline demo (no BACKAI_API_KEY found)" : "Mode: live")
print("Type 'exit' to quit.\n")

// A short scripted exchange so the output is visible even without input.
let demoPrompt = "Hello, who are you?"
print("You: \(demoPrompt)")
print("\(TalkNPTAssistant.assistantName): \(assistant.send(demoPrompt))\n")

// Interactive loop; ends automatically when stdin is closed.
while true {
    print("You: ", terminator: "")
    guard let line = readLine() else { break }
    let input = line.trimmingCharacters(in: .whitespacesAndNewlines)
    if input.isEmpty { continue }
    if input.lowercased() == "exit" || input.lowercased() == "quit" { break }
    print("\(TalkNPTAssistant.assistantName): \(assistant.send(input))\n")
}

print("Goodbye from TalkNPT!")
