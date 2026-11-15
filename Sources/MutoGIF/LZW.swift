// ABOUTME: GIF's variable-width LZW compression of colour indices, from the GIF89a specification.
// ABOUTME: One compressor is reused for every frame so its table is allocated once.

/// Packs codes of varying width into bytes, least significant bit first.
struct BitPacker {
    private(set) var bytes: [UInt8] = []
    private var accumulator: UInt32 = 0
    private var bitCount = 0

    mutating func write(_ code: Int, size: Int) {
        accumulator |= UInt32(code) << UInt32(bitCount)
        bitCount += size
        while bitCount >= 8 {
            bytes.append(UInt8(accumulator & 0xFF))
            accumulator >>= 8
            bitCount -= 8
        }
    }

    mutating func flush() {
        guard bitCount > 0 else { return }
        bytes.append(UInt8(accumulator & 0xFF))
        accumulator = 0
        bitCount = 0
    }
}

struct LZWCompressor {
    private static let codeLimit = 4096
    private static let widestCode = 12

    /// For a code and the value that follows it, the code of the longer sequence. Zero means none yet.
    private var longer = [UInt16](repeating: 0, count: codeLimit * 256)
    private var filledSlots: [Int] = []

    private mutating func forgetSequences() {
        for slot in filledSlots { longer[slot] = 0 }
        filledSlots.removeAll(keepingCapacity: true)
    }

    /// Returns the code stream, not yet split into GIF's sub-blocks.
    mutating func compress(_ indices: [UInt8], minimumCodeSize: Int) -> [UInt8] {
        let clearCode = 1 << minimumCodeSize
        let endCode = clearCode + 1
        var packer = BitPacker()
        var codeSize = minimumCodeSize + 1
        var nextCode = clearCode + 2
        packer.write(clearCode, size: codeSize)

        /// A reader adds one sequence for each code it reads, and widens its codes when that fills the current width.
        func countSequence() {
            guard nextCode < Self.codeLimit else { return }
            nextCode += 1
            if nextCode > (1 << codeSize), codeSize < Self.widestCode { codeSize += 1 }
        }

        if var current = indices.first.map(Int.init) {
            for value in indices.dropFirst() {
                let slot = current << 8 | Int(value)
                let known = Int(longer[slot])
                if known != 0 {
                    current = known
                    continue
                }
                packer.write(current, size: codeSize)
                if nextCode < Self.codeLimit {
                    longer[slot] = UInt16(nextCode)
                    filledSlots.append(slot)
                    countSequence()
                } else {
                    packer.write(clearCode, size: codeSize)
                    forgetSequences()
                    codeSize = minimumCodeSize + 1
                    nextCode = clearCode + 2
                }
                current = Int(value)
            }
            packer.write(current, size: codeSize)
            countSequence()
        }
        packer.write(endCode, size: codeSize)
        packer.flush()
        forgetSequences()
        return packer.bytes
    }
}
