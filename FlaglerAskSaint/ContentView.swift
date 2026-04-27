//  FlaglerAskSaint
//
//  Last Updated by Jeremy Wang on 4/27/26.
import SwiftUI

// Custom colors matching Flagler College's official brand palette
extension Color {
    static let flaglerCrimson = Color(red: 163/255, green: 40/255, blue: 47/255)   // #A3282F
    static let flaglerGold    = Color(red: 255/255, green: 177/255, blue: 0/255)   // #FFB100
}

struct ContentView: View {

    // @StateObject creates and owns the ChatService for the lifetime of this view
    @StateObject private var chatService = ChatService()

    // @State stores simple local view data — changes here trigger a re-render
    @State private var inputText = ""

    // @FocusState lets us track or control keyboard focus programmatically
    @FocusState private var isInputFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                messageList
                Divider()
                    .overlay(Color.flaglerGold.opacity(0.4))
                inputBar
            }
            // Paint the navigation bar in Flagler crimson
            .toolbarBackground(Color.flaglerCrimson, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                // Custom centered title with shield icon and gold accent
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 6) {
                        Image(systemName: "shield.fill")
                            .foregroundStyle(Color.flaglerGold)
                            .font(.subheadline)
                        Text("AskSaint")
                            .font(.headline.bold())
                            .foregroundStyle(.white)
                    }
                }
                // New chat button in the top-right corner
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        chatService.clearMessages()
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .foregroundStyle(Color.flaglerGold)
                    }
                }
                // Spinner shown while the AI is responding
                ToolbarItem(placement: .navigationBarLeading) {
                    if chatService.isLoading {
                        ProgressView()
                            .tint(Color.flaglerGold)
                            .scaleEffect(0.8)
                    }
                }
            }
            // .alert watches errorMessage and shows a dialog whenever it has a value
            .alert("Error", isPresented: .constant(chatService.errorMessage != nil)) {
                Button("Dismiss") { chatService.errorMessage = nil }
            } message: {
                Text(chatService.errorMessage ?? "")
            }
        }
    }

    // The scrollable list of chat messages
    private var messageList: some View {
        // ScrollViewReader gives us a proxy we can use to scroll to specific items
        ScrollViewReader { proxy in
            ScrollView {
                // LazyVStack only renders visible rows — efficient for long lists
                LazyVStack(spacing: 12) {
                    if chatService.messages.isEmpty {
                        emptyState
                    }

                    // ForEach loops over messages and renders a bubble for each one
                    ForEach(chatService.messages) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                    }

                    if chatService.isLoading {
                        TypingIndicator()
                            .id("typing")
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            // onChange fires whenever the observed value changes
            .onChange(of: chatService.messages.count) { _ in
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: chatService.isLoading) { _ in
                scrollToBottom(proxy: proxy)
            }
        }
    }

    // Smoothly scrolls down to the latest message or typing indicator
    private func scrollToBottom(proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.3)) {
            if chatService.isLoading {
                proxy.scrollTo("typing", anchor: .bottom)
            } else if let last = chatService.messages.last {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }

    // Placeholder shown when no messages exist yet
    private var emptyState: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 40)

            // Flagler shield badge built from layered SF Symbols and Text
            ZStack {
                Circle()
                    .fill(Color.flaglerCrimson.opacity(0.08))
                    .frame(width: 110, height: 110)
                Image(systemName: "shield.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Color.flaglerCrimson)
                Text("F")
                    .font(.system(size: 26, weight: .black))
                    .foregroundStyle(Color.flaglerGold)
                    .offset(y: 2)
            }

            Text("AskSaint")
                .font(.title.bold())
                .foregroundStyle(Color.flaglerCrimson)

            Text("Your Flagler College AI assistant.\nAsk about courses, campus, or anything Saints.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer(minLength: 40)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    // The text field and send button pinned to the bottom of the screen
    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            // axis: .vertical allows the TextField to grow taller as the user types
            TextField("Message AskSaint...", text: $inputText, axis: .vertical)
                .lineLimit(1...5)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .focused($isInputFocused)
                .onSubmit {
                    sendMessage()
                }

            Button {
                sendMessage()
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 34))
                    // Ternary operator switches between crimson and gray based on canSend
                    .foregroundStyle(canSend ? Color.flaglerCrimson : Color(.systemGray3))
            }
            .disabled(!canSend)
            // Animates the color change smoothly when canSend flips
            .animation(.easeInOut(duration: 0.15), value: canSend)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.background)
    }

    // Returns true only when there is text and the AI isn't currently responding
    private var canSend: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !chatService.isLoading
    }

    // Grabs the input text, clears the field, and launches the async send operation
    private func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        inputText = ""

        // Task creates a concurrent async context from synchronous (non-async) code
        Task {
            await chatService.sendMessage(text)
        }
    }
}

// A single chat bubble — layout and color shift based on who sent the message
struct MessageBubble: View {
    let message: ChatMessage

    // Convenience property so we don't repeat message.role == .user throughout
    private var isUser: Bool { message.role == .user }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            // Spacer pushes user messages to the right side of the screen
            if isUser { Spacer(minLength: 60) }

            // Saints shield avatar appears only on assistant messages
            if !isUser {
                ZStack {
                    Circle()
                        .fill(Color.flaglerCrimson)
                        .frame(width: 30, height: 30)
                    Image(systemName: "shield.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Color.flaglerGold)
                }
            }

            VStack(alignment: isUser ? .trailing : .leading, spacing: 4) {
                // User messages: plain text in crimson bubble
                // Assistant messages: markdown rendered (bold, bullets, etc.)
                Group {
                    if isUser {
                        Text(message.content)
                    } else {
                        Text(LocalizedStringKey(message.content))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(isUser ? Color.flaglerCrimson : Color(.systemGray5))
                .foregroundStyle(isUser ? .white : .primary)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .textSelection(.enabled)

                // Timestamp shown in small text below each bubble
                Text(message.timestamp.formatted(date: .omitted, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 4)
            }

            // Spacer pushes assistant messages to the left side of the screen
            if !isUser { Spacer(minLength: 60) }
        }
    }
}

// Three animated dots shown while the AI is generating a response
struct TypingIndicator: View {
    @State private var phase = 0

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            // Matches the avatar style used in MessageBubble
            ZStack {
                Circle()
                    .fill(Color.flaglerCrimson)
                    .frame(width: 30, height: 30)
                Image(systemName: "shield.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(Color.flaglerGold)
            }

            HStack(spacing: 5) {
                // ForEach over a range creates three animated dots
                ForEach(0..<3) { i in
                    Circle()
                        .fill(Color.flaglerCrimson.opacity(0.5))
                        .frame(width: 8, height: 8)
                        // Each dot pulses slightly larger when it is the active phase
                        .scaleEffect(phase == i ? 1.4 : 1.0)
                        // repeatForever keeps the animation looping; delay staggers the dots
                        .animation(
                            .easeInOut(duration: 0.4).repeatForever().delay(Double(i) * 0.15),
                            value: phase
                        )
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color(.systemGray5))
            .clipShape(RoundedRectangle(cornerRadius: 18))

            Spacer(minLength: 60)
        }
        .onAppear {
            withAnimation { phase = 0 }
        }
    }
}

// #Preview renders the view in Xcode's canvas without running the full simulator
#Preview {
    ContentView()
}
