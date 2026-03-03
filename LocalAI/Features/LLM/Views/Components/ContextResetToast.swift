//
//  ContextResetToast.swift
//  LocalVoice
//
//  Created by Leo on 1/10/26.
//

import SwiftUI


@available(iOS 26.0, *)
struct ContextResetToast: View {
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.clockwise.circle.fill")
                .foregroundColor(.white)

            Text(message)
                .font(.subheadline)
                .foregroundColor(.white)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(.ultraThinMaterial)
        .background(Color.black.opacity(0.7))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal)
    }
}
