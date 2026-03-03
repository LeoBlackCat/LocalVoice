//
//  StreamingAudioPlayer.swift
//  tts
//
//  Created by Leo on 11/30/25.
//
import AVFoundation
import Combine

final class StreamingAudioPlayer: ObservableObject {
    @Published private(set) var isPlaying = false
    
    private(set) var firstPlaybackTime: Date?
    private var playbackStartTime: Date?
    private(set) var totalSamplesQueued: Int = 0
    private(set) var totalSamplesPlayed: Int = 0
    
    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private static let sampleRate: Double = 24_000
    
    private var pendingCompletions: [() -> Void] = []
    private var pendingBuffers: Int = 0
    private var isStopping = false
    
    private lazy var audioFormat: AVAudioFormat = {
        AVAudioFormat(commonFormat: .pcmFormatFloat32,
                      sampleRate: StreamingAudioPlayer.sampleRate,
                      channels: 1,
                      interleaved: false)!
    }()
    
    init() {
        setupEngine()
    }
    
    deinit {
        stop()
        engine.stop()
    }
    
    /// Start (or restart) the audio engine if needed
    func ensureRunning() {
        configureSession()
        guard !engine.isRunning else { return }
        do {
            try engine.start()
        } catch {
            print("failed to start AVAudioEngine: \(error)")
        }
    }
    
    var currentPlaybackSample: Int {
        let completed = totalSamplesPlayed
        guard let startTime = playbackStartTime else { return completed }
        let elapsed = Date().timeIntervalSince(startTime)
        let estimatedSample = max(0, Int(elapsed * Self.sampleRate))
        return min(completed + estimatedSample, totalSamplesQueued)
    }
    
    /// Queue a sentence for playback. The completion fires after this sentence drains.
    func enqueueSentence(_ samples: [Float], completion: (() -> Void)? = nil) {
        guard !samples.isEmpty else {
            completion?()
            return
        }
        
        ensureRunning()
        
        var appendedCompletion = false
        if let completion = completion {
            pendingCompletions.append(completion)
            appendedCompletion = true
        }
        
        if let buffer = makeBuffer(from: samples) {
            pendingBuffers += 1
            let frameCount = Int(buffer.frameLength)
            playerNode.scheduleBuffer(buffer, at: nil, options: [], completionHandler: { [weak self] in
                self?.handleSentenceFinished(framesPlayed: frameCount)
            })
            let now = Date()
            if !playerNode.isPlaying {
                playerNode.play()
            }
            if firstPlaybackTime == nil {
                firstPlaybackTime = now
            }
            if playbackStartTime == nil {
                playbackStartTime = now
            }
            isPlaying = true
            totalSamplesQueued += samples.count
        } else {
            if appendedCompletion {
                _ = pendingCompletions.popLast()
            }
            completion?()
        }
    }
    
    /// Stop immediately and drop any queued sentences
    func stop() {
        isStopping = true
        playerNode.stop()
        pendingCompletions.removeAll()
        pendingBuffers = 0
        isPlaying = false
        isStopping = false
        firstPlaybackTime = nil
        playbackStartTime = nil
        totalSamplesQueued = 0
        totalSamplesPlayed = 0
    }
    
    /// Called when the current scheduled buffer ends
    private func handleSentenceFinished(framesPlayed: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.isStopping { return }
            
            self.totalSamplesPlayed += Int(framesPlayed)
            self.totalSamplesPlayed = min(self.totalSamplesPlayed, self.totalSamplesQueued)
            
            self.pendingBuffers = max(self.pendingBuffers - 1, 0)
            if !self.pendingCompletions.isEmpty {
                let completion = self.pendingCompletions.removeFirst()
                completion()
            }
            
            if self.pendingBuffers == 0 {
                self.isPlaying = false
                self.playbackStartTime = nil
            }
        }
    }
    
    private func setupEngine() {
        engine.attach(playerNode)
        engine.connect(playerNode, to: engine.mainMixerNode, format: audioFormat)
        configureSession()
        do {
            try engine.start()
        } catch {
            print("failed to start AVAudioEngine: \(error)")
        }
    }
    
    private func makeBuffer(from samples: [Float]) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: audioFormat,
                                            frameCapacity: AVAudioFrameCount(samples.count)) else {
            return nil
        }
        buffer.frameLength = buffer.frameCapacity
        if let channel = buffer.floatChannelData?[0] {
            samples.withUnsafeBufferPointer { src in
                channel.assign(from: src.baseAddress!, count: samples.count)
            }
        }
        return buffer
    }
    
    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            print("failed to configure audio session: \(error)")
        }
    }
}
