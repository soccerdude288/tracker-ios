// SeedID.swift — deterministic UUIDs for seeded fixtures.
//
// The store identifies trackers/events by UUID while the prototype (and every
// golden fixture) uses short string ids ("impat", "ev_jog"). Scenario seeding
// needs a STABLE string-id ↔ UUID mapping so that seeded stores are identical
// across launches and golden-app comparisons can translate ids both ways.
//
// Scheme (16 bytes, not RFC-4122-versioned — any byte pattern is a valid
// Foundation UUID):
//   byte 0      ordinal (declaration index, 0…255). Putting the ordinal FIRST
//               makes uuidString sort order == declaration order, which the
//               store's (createdAt, uuidString) tracker sort relies on when
//               an injected fixed `now` makes all createdAt equal. The engine
//               tie-breaks (events-outer × trackers-inner generation order)
//               depend on that declaration order being preserved.
//   byte 1      namespace (0x01 tracker, 0x02 event)
//   bytes 2…15  the demo id's UTF-8, zero-padded (≤ 14 bytes — all demo ids
//               fit; longest is "ev_soccer", 9). Hex dumps are human-decodable.
// The mapping is bijective for ids ≤ 14 ASCII bytes, so `demoID(of:)` recovers
// the original string exactly.

import Foundation

public enum SeedID {
    public enum Namespace: UInt8, Sendable {
        case tracker = 0x01
        case event = 0x02
    }

    /// Deterministic UUID for a seeded item. Traps on ids that don't fit the
    /// embedding (> 14 UTF-8 bytes) — seed ids are ours to choose.
    public static func uuid(_ ns: Namespace, ordinal: Int, demoID: String) -> UUID {
        precondition((0...255).contains(ordinal), "ordinal out of byte range")
        let utf8 = Array(demoID.utf8)
        precondition(!utf8.isEmpty && utf8.count <= 14, "demo id must be 1–14 UTF-8 bytes")
        var b = [UInt8](repeating: 0, count: 16)
        b[0] = UInt8(ordinal)
        b[1] = ns.rawValue
        for (i, byte) in utf8.enumerated() { b[2 + i] = byte }
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                           b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    /// Recovers the embedded demo id, or nil when the UUID wasn't minted by
    /// `uuid(_:ordinal:demoID:)` (unknown namespace byte / non-ASCII payload).
    public static func demoID(of id: UUID) -> String? {
        let u = id.uuid
        let bytes: [UInt8] = [u.0, u.1, u.2, u.3, u.4, u.5, u.6, u.7,
                              u.8, u.9, u.10, u.11, u.12, u.13, u.14, u.15]
        guard Namespace(rawValue: bytes[1]) != nil else { return nil }
        var payload: [UInt8] = []
        for byte in bytes[2...] {
            if byte == 0 { break }
            guard (0x20...0x7E).contains(byte) else { return nil }   // printable ASCII only
            payload.append(byte)
        }
        // trailing bytes after the first 0 must all be 0 (zero-padded embedding)
        guard !payload.isEmpty, bytes[(2 + payload.count)...].allSatisfy({ $0 == 0 }) else {
            return nil
        }
        return String(decoding: payload, as: UTF8.self)
    }
}
