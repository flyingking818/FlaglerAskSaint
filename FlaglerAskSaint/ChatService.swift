//  FlaglerAskSaint
//
//  Last Updated by Jeremy Wang on 4/27/26.

import Foundation
import Combine

// A struct that represents a single chat message in the conversation
// Identifiable lets SwiftUI use the id to track each message in a ForEach
struct ChatMessage: Identifiable {
    let id = UUID()         // Unique identifier auto-generated for each message
    let role: MessageRole   // Who sent the message: the user or the AI
    let content: String     // The actual text of the message
    let timestamp: Date     // When the message was created

    // An enum restricts the role to exactly two valid values
    // .user is the person typing, .assistant is the AI responding. Those are the two participants in the conversation.
    enum MessageRole {
        case user, assistant
    }
}

// The body we send to the OpenAI API — model name + the list of messages
struct OpenAIRequest: Codable {
    let model: String
    let messages: [OpenAIMessage]
}

// A single message in OpenAI's format: a role string ("user"/"assistant") and text content
struct OpenAIMessage: Codable {
    let role: String
    let content: String
}

// The response from OpenAI — we only need the first choice's message text
struct OpenAIResponse: Codable {
    let choices: [Choice]

    struct Choice: Codable {
        let message: OpenAIMessage
    }
}

// ObservableObject allows SwiftUI views to watch this class for changes
// Any @Published property automatically triggers a view update when it changes
class ChatService: ObservableObject {

    // @Published makes SwiftUI re-render any view that depends on these properties
    @Published var messages: [ChatMessage] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    // Your OpenAI API key — here, please use my API posted on Canvas for the demo. PLEASE MAKE SURE NOT TO SHARE IT OR POST IT ON GITHUB!
    private let openAIAPIKey = "XXX"

    // System prompt that defines AskSaint's personality and scope
    // This is sent with every request but never shown in the UI
    private let systemPrompt = """
        You are AskSaint, the official AI assistant for Flagler College in St. Augustine, Florida. You help students, parents, prospective students, faculty, and staff with questions about Flagler College — including admissions, academic programs, campus life, financial aid,housing, events, history, and anything else related to the college. Be friendly, helpful, and concise. Use markdown formatting in your responses: bold for headings or key terms, bullet points for lists.If you don't know something specific about Flagler, say so honestly and suggest they contact the relevant office directly.
        """

    // Adds the user's message to the list, then fetches the AI's reply
    /*
     @MainActor ensures that code runs on the main thread.
     In Swift, network calls happen on background threads — which is good, because it keeps the UI responsive. But SwiftUI requires that any changes to the UI happen on the main thread. If you update a @Published property from a background thread, you can get crashes or unpredictable behavior.
     
     */
    func sendMessage(_ content: String) async {
        let userMessage = ChatMessage(role: .user, content: content, timestamp: .now)

        await MainActor.run {
            messages.append(userMessage)
            isLoading = true
            errorMessage = nil
        }

        do {
            let reply = try await fetchCompletion()
            let assistantMessage = ChatMessage(role: .assistant, content: reply, timestamp: .now)

            await MainActor.run {
                messages.append(assistantMessage)
                isLoading = false
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                isLoading = false
            }
        }
    }

    // Sends the full conversation history to OpenAI and returns the AI's reply
    // private means this helper is only accessible inside ChatService
    private func fetchCompletion() async throws -> String {
        guard let url = URL(string: "https://api.openai.com/v1/chat/completions") else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // Bearer token authentication — how APIs verify your identity
        request.setValue("Bearer \(openAIAPIKey)", forHTTPHeaderField: "Authorization")

        // Start with the system prompt, then append the full conversation history
        // The system prompt shapes how the AI behaves without appearing in the chat UI
        /*
         $0 is Swift's shorthand argument name for the first parameter in a closure.
         When you write .map { }, Swift automatically provides the current element of the array as $0. It's just a shorter way of writing this:
         swifthistory += messages.map { message in
             OpenAIMessage(role: message.role == .user ? "user" : "assistant", content: message.content)
         }
         
         */
        var history = [OpenAIMessage(role: "system", content: systemPrompt)]
        history += messages.map {
            OpenAIMessage(role: $0.role == .user ? "user" : "assistant", content: $0.content)
        }

        // JSONEncoder converts our Swift structs into JSON data for the request body
        let body = OpenAIRequest(model: "gpt-4o", messages: history)
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)

        // Check that the HTTP status code indicates success (200–299)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            let errorText = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw NSError(domain: "OpenAI", code: 0, userInfo: [NSLocalizedDescriptionKey: errorText])
        }

        // Decode the response and return just the text of the first reply
        let openAIResponse = try JSONDecoder().decode(OpenAIResponse.self, from: data)
        return openAIResponse.choices.first?.message.content ?? "No response"
    }

    // Resets the conversation back to its initial empty state
    func clearMessages() {
        messages.removeAll()
        errorMessage = nil
    }
}
