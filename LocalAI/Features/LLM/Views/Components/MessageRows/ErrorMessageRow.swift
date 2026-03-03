//
//  ErrorMessageRow.swift
//  LocalVoice
//
//  Created by Leo on 1/10/26.
//

import SwiftUI

@available(iOS 26.0, *)
struct ErrorMessageRow: View {
    let content: String
    let errorType: ConversationMessage.ErrorType?
    @EnvironmentObject var styleManager: StyleManager

    private var errorLabel: String {
        switch errorType {
        case .guardrailViolation: return "Safety Guardrails"
        case .generationFailed: return "Generation Failed"
        case .contextOverflow: return "Context Overflow"
        case .insufficientResources: return "Insufficient Resources"
        case .none: return "Error"
        }
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                    Text(styleManager.styledText(errorLabel))
                        .font(styleManager.isNeo ? .caption.weight(.black) : .caption.bold())
                        .foregroundColor(.red)
                }

                Text(content)
                    .font(.callout)
                    .foregroundColor(.primary)
            }
            .padding(12)
            .background(Color.red.opacity(0.1))
            .styledContainer(borderColor: .red, cornerRadius: 12)

            Spacer()
        }
        .padding(.horizontal)
    }
}
