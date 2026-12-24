import Crypto

/// What is needed to open an OpenSSH key file with a passphrase, and used for nothing else.
///
/// CryptoKit has neither bcrypt nor AES in the two forms that these files use. This runs only on the phone of
/// the person, on the person's own file, never on data of a server.
enum KeyFileDecryption {
    /// `bcrypt_pbkdf` of OpenBSD, with which `ssh-keygen` turns a passphrase into a key.
    static func bcryptKey(passphrase: [UInt8], salt: [UInt8], rounds: Int, length: Int) -> [UInt8] {
        let stride = (length + 31) / 32
        let secret = Array(SHA512.hash(data: passphrase))
        var key = [UInt8](repeating: 0, count: length)
        for block in 0..<stride {
            let number = UInt32(block + 1)
            var salted = Array(SHA512.hash(data: salt + (0..<4).map { UInt8(truncatingIfNeeded: number >> (24 - 8 * $0)) }))
            var last = hash(secret: secret, salt: salted)
            var out = last
            for _ in 1..<max(rounds, 1) {
                salted = Array(SHA512.hash(data: last))
                last = hash(secret: secret, salt: salted)
                for index in out.indices { out[index] ^= last[index] }
            }
            // The bytes of all blocks are spread over the key like the teeth of a zip.
            for index in 0..<32 where index * stride + block < length { key[index * stride + block] = out[index] }
        }
        return key
    }

    private static func hash(secret: [UInt8], salt: [UInt8]) -> [UInt8] {
        var fish = Blowfish()
        let (secret, salt) = (words(secret), words(salt))
        fish.expand(key: secret, salt: salt)
        for _ in 0..<64 {
            fish.expand(key: salt, salt: nil)
            fish.expand(key: secret, salt: nil)
        }
        var data = words(Array("OxychromaticBlowfishSwatDynamite".utf8))
        for _ in 0..<64 {
            for index in Swift.stride(from: 0, to: 8, by: 2) {
                (data[index], data[index + 1]) = fish.encrypt(data[index], data[index + 1])
            }
        }
        return data.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> (8 * $0)) } }
    }

    private static func words(_ bytes: [UInt8]) -> [UInt32] {
        Swift.stride(from: 0, to: bytes.count, by: 4).map { start in
            bytes[start..<start + 4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        }
    }

    private struct Blowfish {
        private var p = Array(BlowfishTables.words[0..<18])
        private var s = Array(BlowfishTables.words[18...])

        @inline(__always)
        func encrypt(_ left: UInt32, _ right: UInt32) -> (UInt32, UInt32) {
            p.withUnsafeBufferPointer { p in s.withUnsafeBufferPointer { s in Self.encrypt(left, right, p, s) } }
        }

        @inline(__always)
        private static func encrypt(
            _ left: UInt32, _ right: UInt32, _ p: UnsafeBufferPointer<UInt32>, _ s: UnsafeBufferPointer<UInt32>
        ) -> (UInt32, UInt32) {
            var (l, r) = (left ^ p[0], right)
            var round = 1
            while round < 17 {
                r ^= mix(l, s) ^ p[round]
                l ^= mix(r, s) ^ p[round + 1]
                round += 2
            }
            return (r ^ p[17], l)
        }

        @inline(__always)
        private static func mix(_ x: UInt32, _ s: UnsafeBufferPointer<UInt32>) -> UInt32 {
            let a = s[Int(x >> 24)] &+ s[256 + Int(x >> 16 & 0xFF)]
            return (a ^ s[512 + Int(x >> 8 & 0xFF)]) &+ s[768 + Int(x & 0xFF)]
        }

        /// Both have 16 words (64 bytes), always.
        mutating func expand(key: [UInt32], salt: [UInt32]?) {
            for index in 0..<18 { p[index] ^= key[index % 16] }
            p.withUnsafeMutableBufferPointer { p in
                s.withUnsafeMutableBufferPointer { s in
                    var (l, r) = (UInt32(0), UInt32(0))
                    var position = 0
                    func step() {
                        if let salt {
                            l ^= salt[position]
                            r ^= salt[position + 1]
                            position = (position + 2) % 16
                        }
                        (l, r) = Self.encrypt(l, r, UnsafeBufferPointer(p), UnsafeBufferPointer(s))
                    }
                    for index in Swift.stride(from: 0, to: 18, by: 2) {
                        step()
                        (p[index], p[index + 1]) = (l, r)
                    }
                    for index in Swift.stride(from: 0, to: 1024, by: 2) {
                        step()
                        (s[index], s[index + 1]) = (l, r)
                    }
                }
            }
        }
    }

    /// AES-256 as in FIPS 197, one block at a time.
    struct AES256 {
        private static let box: [UInt8] = {
            var box = [UInt8](repeating: 0x63, count: 256)
            var (p, q) = (UInt8(1), UInt8(1))
            repeat {
                p = p ^ (p << 1) ^ (p & 0x80 != 0 ? 0x1B : 0)  // times 3
                q ^= q << 1  // divided by 3
                q ^= q << 2
                q ^= q << 4
                if q & 0x80 != 0 { q ^= 0x09 }
                func turned(_ bits: UInt8) -> UInt8 { q << bits | q >> (8 - bits) }
                box[Int(p)] = q ^ turned(1) ^ turned(2) ^ turned(3) ^ turned(4) ^ 0x63
            } while p != 1
            return box
        }()
        private static let inverseBox: [UInt8] = {
            var inverse = [UInt8](repeating: 0, count: 256)
            for (index, value) in box.enumerated() { inverse[Int(value)] = UInt8(index) }
            return inverse
        }()

        private var roundKeys: [UInt8]

        /// `key` has 32 bytes.
        init(key: [UInt8]) {
            roundKeys = key
            var constant: UInt8 = 1
            for index in 8..<60 {
                var word = Array(roundKeys[(index * 4 - 4)..<(index * 4)])
                if index % 8 == 0 {
                    word = [word[1], word[2], word[3], word[0]].map { Self.box[Int($0)] }
                    word[0] ^= constant
                    constant <<= 1
                } else if index % 8 == 4 {
                    word = word.map { Self.box[Int($0)] }
                }
                for byte in 0..<4 { roundKeys.append(roundKeys[(index - 8) * 4 + byte] ^ word[byte]) }
            }
        }

        private static func times(_ a: UInt8, _ b: UInt8) -> UInt8 {
            var (a, b, result) = (a, b, UInt8(0))
            while b != 0 {
                if b & 1 != 0 { result ^= a }
                a = a << 1 ^ (a & 0x80 != 0 ? 0x1B : 0)
                b >>= 1
            }
            return result
        }

        private func add(_ round: Int, to state: inout [UInt8]) {
            for index in 0..<16 { state[index] ^= roundKeys[round * 16 + index] }
        }

        private static func mix(_ state: inout [UInt8], _ factors: [UInt8]) {
            for column in 0..<4 {
                let old = Array(state[column * 4..<column * 4 + 4])
                for row in 0..<4 {
                    state[column * 4 + row] = (0..<4).reduce(0) { $0 ^ times(old[$1], factors[($1 - row + 4) % 4]) }
                }
            }
        }

        func encrypt(_ block: [UInt8]) -> [UInt8] {
            var state = block
            add(0, to: &state)
            for round in 1...14 {
                state = (0..<16).map { Self.box[Int(state[($0 + $0 % 4 * 4) % 16])] }
                if round < 14 { Self.mix(&state, [2, 3, 1, 1]) }
                add(round, to: &state)
            }
            return state
        }

        func decrypt(_ block: [UInt8]) -> [UInt8] {
            var state = block
            add(14, to: &state)
            for round in Swift.stride(from: 13, through: 0, by: -1) {
                state = (0..<16).map { Self.inverseBox[Int(state[($0 + 16 - $0 % 4 * 4) % 16])] }
                add(round, to: &state)
                if round > 0 { Self.mix(&state, [14, 11, 13, 9]) }
            }
            return state
        }

        /// `aes256-ctr`: the same in both directions.
        func counterMode(_ data: [UInt8], start: [UInt8]) -> [UInt8] {
            var counter = start
            var out: [UInt8] = []
            for offset in Swift.stride(from: 0, to: data.count, by: 16) {
                let stream = encrypt(counter)
                for index in offset..<min(offset + 16, data.count) { out.append(data[index] ^ stream[index - offset]) }
                for index in counter.indices.reversed() {
                    counter[index] &+= 1
                    if counter[index] != 0 { break }
                }
            }
            return out
        }

        /// `aes256-cbc`, which `ssh-keygen` used until 2017. `data` consists of whole blocks.
        func decryptChained(_ data: [UInt8], start: [UInt8]) -> [UInt8] {
            var previous = start
            var out: [UInt8] = []
            for offset in Swift.stride(from: 0, to: data.count, by: 16) {
                let block = Array(data[offset..<offset + 16])
                out += zip(decrypt(block), previous).map { $0 ^ $1 }
                previous = block
            }
            return out
        }
    }
}
