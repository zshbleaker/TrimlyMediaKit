//
//  QuickTimeBoxWriter.swift
//  TrimlyMediaKit
//
//  Big-endian QuickTime box writing for `QuickTimeTrackMetadata.metaBox`. Sizes
//  are patched in when a box closes, so nesting reads like the tree.
//

import Foundation

nonisolated struct QuickTimeBoxWriter {
    private(set) var bytes: [UInt8] = []

    mutating func u32(_ value: UInt32) {
        withUnsafeBytes(of: value.bigEndian) { bytes.append(contentsOf: $0) }
    }

    mutating func fourCC(_ code: String) {
        precondition(code.utf8.count == 4, "four-character code")
        bytes.append(contentsOf: code.utf8)
    }

    mutating func append(_ data: Data) { bytes.append(contentsOf: data) }

    mutating func zeros(_ count: Int) { bytes.append(contentsOf: repeatElement(0, count: count)) }

    /// A box whose size is patched when `body` returns.
    mutating func box(_ type: String, _ body: (inout QuickTimeBoxWriter) throws -> Void) throws {
        let start = bytes.count
        u32(0)
        fourCC(type)
        try body(&self)
        guard let size = UInt32(exactly: bytes.count - start) else { throw QuickTimeTrackMetadata.WriteError.malformed }
        withUnsafeBytes(of: size.bigEndian) { bytes.replaceSubrange(start..<(start + 4), with: $0) }
    }

    /// A box that starts with a version byte and 24 bits of flags, all zero.
    mutating func fullBox(_ type: String, _ body: (inout QuickTimeBoxWriter) throws -> Void) throws {
        try box(type) { writer in
            writer.u32(0)
            try body(&writer)
        }
    }
}
