//
//  ColorCircle.swift
//  LocalVoice
//
//  Created by Leo on 12/22/25.
//

import SwiftUI


struct ColorCircle: View {
    let color: Color
    let isSelected: Bool

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 40, height: 40)
            .overlay(
                Circle()
                    .stroke(Color.primary.opacity(0.2), lineWidth: 1)
            )
            .overlay(
                Image(systemName: "checkmark")
                    .foregroundColor(.black)
                    .opacity(isSelected ? 1 : 0)
            )
    }
}
