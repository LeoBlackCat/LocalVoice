import SwiftUI
import NeoBrutalism

struct NeoBrutalismTTSView: View {
    @StateObject private var viewModel = TTSViewModel()
    @StateObject private var settings = TTSSettings.shared
    @EnvironmentObject var styleManager: StyleManager

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Title
                Text("Text-to-Speech")
                    .font(.system(size: 32, weight: .black))
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                // Status
                StatusSection(status: viewModel.status)
                
                // Input Card
                NBFlatCard(type: .neutral) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("INPUT TEXT")
                            .font(.caption.bold())
                        
                        TextEditor(text: $viewModel.inputText)
                            .frame(height: 150)
                            .padding(4)
                            .background(styleManager.inputBackground)
                            .cornerRadius(4)
                    }
                }
                
                // Voice Selection
                NBFlatCard(type: .neutral) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("VOICE")
                            .font(.caption.bold())
                        
                        HStack {
                            Image(systemName: "person.wave.2.fill")
                            Text(viewModel.voiceManager.selectedVoice?.displayName ?? "Select Voice")
                                .fontWeight(.bold)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                        }
                        .padding()
                        .background(styleManager.neoBackground)
                        .border(Color.black, width: 2)
                    }
                }
                
                // Generate Button
                Button {
                    if viewModel.useStreamingMode {
                        viewModel.generateStreaming()
                    } else {
                        viewModel.generateAndPlay()
                    }
                } label: {
                    HStack {
                        Image(systemName: viewModel.isGenerating ? "stop.fill" : "play.fill")
                        Text(viewModel.isGenerating ? "STOPPING..." : "GENERATE SPEECH")
                            .fontWeight(.black)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.neoBrutalism())
                .disabled(viewModel.isGenerating && !viewModel.isStreaming)
                
                
                // Metrics
                NBFlatCard(type: .neutral) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("METRICS")
                            .font(.caption.bold())
                        
                        HStack {
                            MetricItem(label: "RT Ratio", value: String(format: "%.2fx", viewModel.latestRealtimeRatio))
                            Spacer()
                            MetricItem(label: "Latency", value: String(format: "%.0fms", viewModel.generationTime * 1000))
                        }
                    }
                }
            }
            .padding()
        }
        .background(Color(white: 0.95))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            Task {
                await viewModel.initialize()
            }
        }
    }
}

struct MetricItem: View {
    let label: String
    let value: String
    
    var body: some View {
        VStack(alignment: .leading) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.secondary)
            Text(value)
                .font(.system(size: 16, weight: .black))
        }
    }
}
