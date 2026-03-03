//
//  EmbeddingMethodType.swift
//  tts
//
//  Created by Leo on 11/22/25.
//


// MARK: - Embedding Method Enum

enum EmbeddingMethodType: String, CaseIterable {
    case mltensor = "mltensor"
    case onnx = "onnx"

    var displayName: String {
        switch self {
        case .mltensor: return "MLTensor"
        case .onnx: return "ONNX"
        }
    }
}