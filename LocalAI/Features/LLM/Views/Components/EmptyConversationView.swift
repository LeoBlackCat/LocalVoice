//
//  EmptyConversationView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Empty Conversation View

@available(iOS 18.0, *)
struct EmptyConversationView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "brain.head.profile")
                .font(.system(size: 60))
                .foregroundColor(.gray)

            Text("Start a Conversation")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Test Apple's FoundationModels with different personalities")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            VStack(alignment: .leading, spacing: 8) {
                Text("Try asking:")
                    .font(.caption)
                    .foregroundColor(.secondary)

                ForEach(examplePrompts, id: \.self) { prompt in
                    Text("• \(prompt)")
                        .font(.caption)
                        .foregroundColor(.blue)
                }
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(10)
        }
        .padding(.top, 60)
    }

    private let examplePrompts = [
        "What's the weather like today?",
        "Tell me a joke",
        "Explain quantum computing",
        "Write a haiku about AI"
    ]
}
