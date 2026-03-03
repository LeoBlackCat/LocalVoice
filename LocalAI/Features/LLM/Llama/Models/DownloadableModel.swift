//
//  DownloadableModel.swift
//  Local LLM Model Definitions
//
//  Catalog of GGUF models available for download from HuggingFace
//

import Foundation

/// Represents a GGUF model available for download
struct DownloadableModel: Identifiable, Codable, Hashable {
    let id: String              // Unique identifier e.g. "llama-3.2-1b-instruct"
    let name: String            // Display name e.g. "Llama 3.2 1B Instruct"
    let description: String     // Brief description
    let sizeBytes: Int64        // Model file size
    let quantization: String    // e.g. "Q4_K_M"
    let url: URL                // HuggingFace download URL
    let filename: String        // Local filename e.g. "llama-3.2-1b-instruct-q4_k_m.gguf"
    let contextLength: Int      // Max context window
    let parameters: String      // e.g. "1B", "0.5B"
    let promptFormat: PromptFormat  // Chat template format

    var sizeDisplay: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }

    /// Chat template format for different model families
    enum PromptFormat: String, Codable {
        case llama3     // <|begin_of_text|><|start_header_id|>system<|end_header_id|>
        case qwen2      // <|im_start|>system\n...<|im_end|>
        case gemma      // <start_of_turn>user\n...<end_of_turn>
    }

    /// The recommended model for first-time users (smallest, fastest to download)
    static var recommended: DownloadableModel {
        // Qwen 2.5 0.5B is the smallest at ~400MB
        catalog.first { $0.id == "qwen2.5-0.5b-instruct" } ?? catalog[0]
    }

    /// All available models for download
    static let catalog: [DownloadableModel] = [
        DownloadableModel(
            id: "llama-3.2-1b-instruct",
            name: "Llama 3.2 1B Instruct",
            description: "Meta's compact instruction-tuned model, great for chat",
            sizeBytes: 1_300_000_000,  // ~1.3GB Q4_K_M
            quantization: "Q4_K_M",
            url: URL(string: "https://huggingface.co/bartowski/Llama-3.2-1B-Instruct-GGUF/resolve/main/Llama-3.2-1B-Instruct-Q4_K_M.gguf")!,
            filename: "llama-3.2-1b-instruct-q4_k_m.gguf",
            contextLength: 131072,
            parameters: "1B",
            promptFormat: .llama3
        ),
        DownloadableModel(
            id: "llama-3.2-3b-instruct",
            name: "Llama 3.2 3B Instruct",
            description: "Meta's balanced model, excellent quality/size ratio",
            sizeBytes: 2_020_000_000,  // ~2.02GB Q4_K_M
            quantization: "Q4_K_M",
            url: URL(string: "https://huggingface.co/bartowski/Llama-3.2-3B-Instruct-GGUF/resolve/main/Llama-3.2-3B-Instruct-Q4_K_M.gguf")!,
            filename: "Llama-3.2-3B-Instruct-Q4_K_M.gguf",
            contextLength: 131072,
            parameters: "3B",
            promptFormat: .llama3
        ),
        DownloadableModel(
            id: "qwen2.5-0.5b-instruct",
            name: "Qwen 2.5 0.5B Instruct",
            description: "Alibaba's ultra-compact model, fastest inference",
            sizeBytes: 400_000_000,    // ~400MB Q4_K_M
            quantization: "Q4_K_M",
            url: URL(string: "https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf")!,
            filename: "qwen2.5-0.5b-instruct-q4_k_m.gguf",
            contextLength: 32768,
            parameters: "0.5B",
            promptFormat: .qwen2
        ),
        DownloadableModel(
            id: "qwen2.5-1.5b-instruct",
            name: "Qwen 2.5 1.5B Instruct",
            description: "Alibaba's balanced model, good quality/speed tradeoff",
            sizeBytes: 1_100_000_000,  // ~1.1GB Q4_K_M
            quantization: "Q4_K_M",
            url: URL(string: "https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf")!,
            filename: "qwen2.5-1.5b-instruct-q4_k_m.gguf",
            contextLength: 32768,
            parameters: "1.5B",
            promptFormat: .qwen2
        ),
        DownloadableModel(
            id: "gemma-2-2b-it",
            name: "Gemma 2 2B Instruct",
            description: "Google's efficient model, strong performance",
            sizeBytes: 1_600_000_000,  // ~1.6GB Q4_K_M
            quantization: "Q4_K_M",
            url: URL(string: "https://huggingface.co/bartowski/gemma-2-2b-it-GGUF/resolve/main/gemma-2-2b-it-Q4_K_M.gguf")!,
            filename: "gemma-2-2b-it-q4_k_m.gguf",
            contextLength: 8192,
            parameters: "2B",
            promptFormat: .gemma
        ),
        DownloadableModel(
            id: "gemma-3-1b-it",
            name: "Gemma 3 1B Instruct",
            description: "Google's latest 1B model, better than Gemma 2 2B",
            sizeBytes: 806_000_000,  // ~806MB Q4_K_M
            quantization: "Q4_K_M",
            url: URL(string: "https://huggingface.co/ggml-org/gemma-3-1b-it-GGUF/resolve/main/gemma-3-1b-it-Q4_K_M.gguf")!,
            filename: "gemma-3-1b-it-Q4_K_M.gguf",
            contextLength: 32768,
            parameters: "1B",
            promptFormat: .gemma
        ),
        DownloadableModel(
            id: "gemma-3-4b-it",
            name: "Gemma 3 4B Instruct",
            description: "Google's powerful 4B model, best quality (2.5GB)",
            sizeBytes: 2_490_000_000,  // ~2.49GB Q4_K_M
            quantization: "Q4_K_M",
            url: URL(string: "https://huggingface.co/ggml-org/gemma-3-4b-it-GGUF/resolve/main/gemma-3-4b-it-Q4_K_M.gguf")!,
            filename: "gemma-3-4b-it-Q4_K_M.gguf",
            contextLength: 131072,
            parameters: "4B",
            promptFormat: .gemma
        )
    ]
}

/// Status of a model download/installation
enum ModelStatus: Equatable {
    case notDownloaded
    case downloading(progress: Double)
    case downloaded
    case loading
    case loaded
    case error(message: String)

    var isDownloaded: Bool {
        switch self {
        case .downloaded, .loading, .loaded:
            return true
        default:
            return false
        }
    }
}
