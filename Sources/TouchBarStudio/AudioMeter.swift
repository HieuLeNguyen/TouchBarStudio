import Foundation
import CoreAudio
import AudioToolbox
import Accelerate

/// Đọc âm thanh đang phát ra loa (Core Audio process tap, macOS 14.2+)
/// và chia thành các dải tần cho thanh đo âm.
final class AudioMeter {
    static let bandCount = 9
    private let fftSize = 1024

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "audiometer", qos: .userInteractive)

    private let lock = NSLock()
    private var bands = [Float](repeating: 0, count: AudioMeter.bandCount)
    private var lastSignal = Date.distantPast
    private var ring = [Float]()
    private var fft: vDSP.FFT<DSPSplitComplex>?
    private let window: [Float]

    private(set) var isRunning = false

    init() {
        window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: fftSize, isHalfWindow: false)
        fft = vDSP.FFT(log2n: vDSP_Length(log2(Float(fftSize))), radix: .radix2, ofType: DSPSplitComplex.self)
    }

    /// Mức 0...1 của từng dải. Trả về nil nếu không đọc được âm thật (chưa cấp quyền).
    func levels() -> [Float]? {
        lock.lock(); defer { lock.unlock() }
        guard isRunning, Date().timeIntervalSince(lastSignal) < 2 else { return nil }
        return bands
    }

    private var lastAttempt = Date.distantPast

    func start() {
        // Lỗi (chưa cấp quyền ghi âm hệ thống...) thì 15 giây sau mới thử lại, khỏi tạo thiết bị liên tục
        guard !isRunning, Date().timeIntervalSince(lastAttempt) > 15 else { return }
        lastAttempt = Date()
        // Thu âm thanh hệ thống (process tap) có từ macOS 14.2; máy cũ hơn thì thanh đo âm chạy hiệu ứng mẫu
        guard #available(macOS 14.2, *) else { return }
        let desc = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        desc.uuid = UUID()
        desc.muteBehavior = .unmuted
        desc.isPrivate = true
        desc.name = "TouchBarStudio meter"
        guard AudioHardwareCreateProcessTap(desc, &tapID) == noErr else { return }

        guard let outputUID = Self.defaultOutputUID() else { return }
        let dict: [String: Any] = [
            kAudioAggregateDeviceNameKey: "TouchBarStudio Tap",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapDriftCompensationKey: true,
                                               kAudioSubTapUIDKey: desc.uuid.uuidString]],
        ]
        guard AudioHardwareCreateAggregateDevice(dict as CFDictionary, &aggregateID) == noErr else { stop(); return }

        let status = AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, queue) { [weak self] _, input, _, _, _ in
            self?.process(input)
        }
        guard status == noErr, AudioDeviceStart(aggregateID, procID) == noErr else { stop(); return }
        isRunning = true
        lastAttempt = .distantPast
    }

    func stop() {
        if let procID, aggregateID != kAudioObjectUnknown {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
        }
        if aggregateID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggregateID) }
        if tapID != kAudioObjectUnknown, #available(macOS 14.2, *) { AudioHardwareDestroyProcessTap(tapID) }
        procID = nil
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
        isRunning = false
    }

    private func process(_ input: UnsafePointer<AudioBufferList>) {
        let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let buf = list.first, let data = buf.mData else { return }
        let channels = max(1, Int(buf.mNumberChannels))
        let frames = Int(buf.mDataByteSize) / MemoryLayout<Float>.size / channels
        let samples = data.assumingMemoryBound(to: Float.self)
        for i in 0..<frames {
            var s: Float = 0
            for c in 0..<channels { s += samples[i * channels + c] }
            ring.append(s / Float(channels))
        }
        guard ring.count >= fftSize else { return }
        let chunk = Array(ring.suffix(fftSize))
        ring.removeAll(keepingCapacity: true)
        analyze(chunk)
    }

    private func analyze(_ chunk: [Float]) {
        guard let fft else { return }
        let half = fftSize / 2
        let windowed = vDSP.multiply(chunk, window)
        var real = [Float](repeating: 0, count: half), imag = [Float](repeating: 0, count: half)
        var mags = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { rp in
            imag.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                windowed.withUnsafeBufferPointer { wp in
                    wp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(half))
                    }
                }
                fft.forward(input: split, output: &split)
                vDSP.absolute(split, result: &mags)
            }
        }

        // Chia dải theo thang log từ ~60Hz đến ~12kHz (giả định 48kHz)
        var out = [Float](repeating: 0, count: Self.bandCount)
        let lo = log2(Float(2)), hi = log2(Float(half / 2))
        var peak: Float = 0
        for b in 0..<Self.bandCount {
            let a = Int(pow(2, lo + (hi - lo) * Float(b) / Float(Self.bandCount)))
            let z = max(a + 1, Int(pow(2, lo + (hi - lo) * Float(b + 1) / Float(Self.bandCount))))
            let avg = vDSP.mean(mags[a..<min(z, half)])
            let db = 20 * log10(max(avg / Float(fftSize), 1e-7))
            out[b] = max(0, min(1, (db + 70) / 55))
            peak = max(peak, avg)
        }
        lock.lock()
        for b in 0..<Self.bandCount {
            // lên nhanh, xuống chậm cho cảm giác giống đồng hồ đo thật
            bands[b] = out[b] > bands[b] ? out[b] : bands[b] * 0.82 + out[b] * 0.18
        }
        if peak > 1e-4 { lastSignal = Date() }
        lock.unlock()
    }

    private static func defaultOutputUID() -> String? {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var dev = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &dev) == noErr else { return nil }
        addr.mSelector = kAudioDevicePropertyDeviceUID
        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &uid) == noErr, let uid else { return nil }
        return uid.takeRetainedValue() as String
    }
}
