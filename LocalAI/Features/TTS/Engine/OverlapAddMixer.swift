//
//  OverlapAddMixer.swift
//  tts
//
//  Created by Leo on 12/01/25.
//

import Foundation

/// Performs linear overlap-add smoothing between sequential chunks and
/// returns only the newly available samples after each append.
final class OverlapAddMixer {
    private let strideLength: Int
    private let overlapSamples: Int
    private var frames: [[Float]] = []
    private var processedSamples = 0

    init(framesPerChunk: Int, samplesPerFrame: Int = 480, overlapMultiplier: Int = 1) {
        self.strideLength = framesPerChunk * samplesPerFrame
        self.overlapSamples = overlapMultiplier * samplesPerFrame
    }

    func reset() {
        frames.removeAll()
        processedSamples = 0
    }

    func appendChunk(_ samples: [Float]) -> [Float] {
        guard !samples.isEmpty else { return [] }
        frames.append(samples)
        return consumeNewSamples()
    }

    func flushRemaining() -> [Float] {
        return consumeNewSamples()
    }

    private func consumeNewSamples() -> [Float] {
        let processed = linearOverlapAdd(frames: frames, stride: strideLength)
        guard processedSamples < processed.count else { return [] }
        let newSamples = Array(processed[processedSamples..<processed.count])
        processedSamples = processed.count
        return newSamples
    }

    private func linearOverlapAdd(frames: [[Float]], stride: Int) -> [Float] {
        guard !frames.isEmpty else { return [] }

        var totalSize = 0
        for (index, frame) in frames.enumerated() {
            let frameEnd = stride * index + frame.count
            totalSize = max(totalSize, frameEnd)
        }

        var sumWeight = [Float](repeating: 0, count: totalSize)
        var output = [Float](repeating: 0, count: totalSize)

        var offset = 0
        for frame in frames {
            let frameLength = frame.count
            let window = makeWindow(length: frameLength)

            for (i, sample) in frame.enumerated() {
                let pos = offset + i
                if pos < totalSize {
                    output[pos] += window[i] * sample
                    sumWeight[pos] += window[i]
                }
            }

            offset += stride
        }

        for i in 0..<totalSize where sumWeight[i] > 0 {
            output[i] /= sumWeight[i]
        }

        return output
    }

    private func makeWindow(length: Int) -> [Float] {
        guard overlapSamples > 0 else {
            return Array(repeating: 1.0, count: length)
        }

        let fadeSamples = min(overlapSamples, length / 2)
        var window = [Float](repeating: 1.0, count: length)

        for i in 0..<fadeSamples {
            let t = Float(i + 1) / Float(fadeSamples + 1)
            window[i] = t
            window[length - 1 - i] = t
        }

        return window
    }
}
