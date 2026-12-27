//
//  Decompress.swift
//  Debox
//

import Foundation
import Compression

@_silgen_name("BZ2_bzBuffToBuffDecompress")
nonisolated private func debox_bz2Decompress(
    _ dest: UnsafeMutablePointer<CChar>?,
    _ destLen: UnsafeMutablePointer<UInt32>?,
    _ source: UnsafeMutablePointer<CChar>?,
    _ sourceLen: UInt32,
    _ small: Int32,
    _ verbosity: Int32
) -> Int32

@_silgen_name("lzma_stream_buffer_decode")
nonisolated private func debox_lzmaDecode(
    _ memlimit: UnsafeMutablePointer<UInt64>?,
    _ flags: UInt32,
    _ allocator: UnsafeRawPointer?,
    _ input: UnsafePointer<UInt8>?,
    _ inPos: UnsafeMutablePointer<Int>?,
    _ inSize: Int,
    _ out: UnsafeMutablePointer<UInt8>?,
    _ outPos: UnsafeMutablePointer<Int>?,
    _ outSize: Int
) -> Int32

nonisolated enum Decompressor {
    enum Failure: LocalizedError {
        case corrupted

        var errorDescription: String? { "压缩数据损坏" }
    }

    nonisolated static func decompress(_ data: Data, name: String) throws -> Data {
        let lower = name.lowercased()
        if lower.hasSuffix(".gz") { return try gunzip(data) }
        if lower.hasSuffix(".bz2") { return try bunzip2(data) }
        if lower.hasSuffix(".xz") { return try unxz(data) }
        return data
    }

    // MARK: - gzip (RFC 1952, DEFLATE payload)

    nonisolated static func gunzip(_ data: Data) throws -> Data {
        let bytes = [UInt8](data)
        guard bytes.count > 18, bytes[0] == 0x1F, bytes[1] == 0x8B, bytes[2] == 0x08 else {
            throw Failure.corrupted
        }
        let flags = bytes[3]
        var index = 10
        if flags & 0x04 != 0 {
            guard index + 2 <= bytes.count else { throw Failure.corrupted }
            let length = Int(bytes[index]) | (Int(bytes[index + 1]) << 8)
            index += 2 + length
        }
        if flags & 0x08 != 0 {
            while index < bytes.count && bytes[index] != 0 { index += 1 }
            index += 1
        }
        if flags & 0x10 != 0 {
            while index < bytes.count && bytes[index] != 0 { index += 1 }
            index += 1
        }
        if flags & 0x02 != 0 { index += 2 }
        guard index + 8 <= bytes.count else { throw Failure.corrupted }

        let deflate = Array(bytes[index..<(bytes.count - 8)])
        let trailing = bytes.count - 4
        let isize = Int(bytes[trailing])
            | (Int(bytes[trailing + 1]) << 8)
            | (Int(bytes[trailing + 2]) << 16)
            | (Int(bytes[trailing + 3]) << 24)

        var capacity = max(isize, 1 << 20)
        for _ in 0..<3 {
            var output = [UInt8](repeating: 0, count: capacity)
            let written = deflate.withUnsafeBufferPointer { source -> Int in
                output.withUnsafeMutableBufferPointer { destination -> Int in
                    guard let src = source.baseAddress, let dst = destination.baseAddress else { return 0 }
                    return compression_decode_buffer(dst, capacity, src, deflate.count, nil, COMPRESSION_ZLIB)
                }
            }
            if written > 0 {
                return Data(output.prefix(written))
            }
            capacity *= 4
        }
        throw Failure.corrupted
    }

    // MARK: - bzip2

    nonisolated static func bunzip2(_ data: Data) throws -> Data {
        guard !data.isEmpty, data.count <= Int(UInt32.max) else { throw Failure.corrupted }
        var capacity = max(data.count * 4, 1 << 20)
        for _ in 0..<10 {
            var output = [UInt8](repeating: 0, count: capacity)
            var outputLength = UInt32(capacity)
            let status: Int32 = data.withUnsafeBytes { raw -> Int32 in
                guard let rawBase = raw.baseAddress else { return -1 }
                let source = UnsafeMutableRawPointer(mutating: rawBase).assumingMemoryBound(to: CChar.self)
                return output.withUnsafeMutableBufferPointer { buffer -> Int32 in
                    guard let base = buffer.baseAddress else { return -1 }
                    return base.withMemoryRebound(to: CChar.self, capacity: capacity) { charBase in
                        debox_bz2Decompress(charBase, &outputLength, source, UInt32(data.count), 0, 0)
                    }
                }
            }
            if status == 0 {
                return Data(output.prefix(Int(outputLength)))
            }
            if status == -3 { // BZ_OUTBUFF_FULL
                capacity *= 2
                continue
            }
            throw Failure.corrupted
        }
        throw Failure.corrupted
    }

    // MARK: - xz

    nonisolated static func unxz(_ data: Data) throws -> Data {
        guard !data.isEmpty else { return Data() }
        var capacity = max(data.count * 4, 1 << 20)
        for _ in 0..<10 {
            var output = [UInt8](repeating: 0, count: capacity)
            var inputPosition = 0
            var outputPosition = 0
            var memoryLimit: UInt64 = UInt64.max
            let status: Int32 = data.withUnsafeBytes { raw -> Int32 in
                let input = raw.bindMemory(to: UInt8.self).baseAddress
                return output.withUnsafeMutableBufferPointer { buffer -> Int32 in
                    debox_lzmaDecode(
                        &memoryLimit, 0, nil,
                        input, &inputPosition, data.count,
                        buffer.baseAddress, &outputPosition, capacity
                    )
                }
            }
            if status == 0 {
                return Data(output.prefix(outputPosition))
            }
            if status == 10 { // LZMA_BUF_ERROR
                capacity *= 2
                continue
            }
            throw Failure.corrupted
        }
        throw Failure.corrupted
    }
}
