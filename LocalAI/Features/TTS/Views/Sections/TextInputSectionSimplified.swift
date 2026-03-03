//
//  TextInputSectionSimplified.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


struct TextInputSectionSimplified: View {
    @ObservedObject var viewModel: TTSViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Streaming Mode")
                    .font(.subheadline)
                Spacer()
                Toggle(isOn: $viewModel.useStreamingMode) {
                    Text(viewModel.useStreamingMode ? "On" : "Off")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .labelsHidden()
            }

            Picker("Engine", selection: $viewModel.selectedEngine) {
                ForEach(TTSSettings.Engine.allCases) { engine in
                    Text(engine.displayName).tag(engine)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                Text("Text to Speak")
                    .font(.headline)
                Spacer()
                Text("\(viewModel.inputText.count) chars")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            TextEditor(text: $viewModel.inputText)
                .frame(minHeight: 150)
                .padding(8)
                .background(Color(.systemGray6))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.blue.opacity(0.3), lineWidth: 1)
                )
        }
    }
}
