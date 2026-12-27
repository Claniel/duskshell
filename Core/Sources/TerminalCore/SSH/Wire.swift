import NIOCore
import NIOSSH

/// What the server asked for with "keyboard-interactive".
struct LoginQuestions: Equatable {
    var title: String
    var instruction: String
    var prompts: [LoginPrompt]
}

struct LoginFailure: Equatable {
    /// The names of all ways that are still open, also those that the library does not know.
    var methods: [String]
    /// One step was right, but the server wants another one.
    var partial: Bool
}

protocol WireObserver: AnyObject {
    /// Bytes, whatever they are.
    func wireReceivedSomething()
    /// A message that was decrypted and is genuine. Only this proves that the connection still works.
    func wireReceivedMessage()
    func wire(failedLogin: LoginFailure)
    func wire(asks: LoginQuestions)
    /// A message 60 that does not belong to "keyboard-interactive": the password has to be changed.
    func wireWantsNewPassword()
    /// New keys are in use: what was held back may be sent now.
    func wireMaySendAgain()
}

/// Sits between the network and `NIOSSHHandler` and does what the library has no public way for:
///
/// - It hands over one SSH packet at a time. The library loses what a channel wants to send while the keys
///   are being renewed; with whole packets one knows exactly when that is, and holds everything back.
/// - It reads why the server closes, and which ways to log in it offers.
/// - It adds "keyboard-interactive" (RFC 4256) and keep alive packets.
///
/// It gets to see the plain messages through `TappedCipher`, which stands around the library's own
/// AES-GCM. Nothing here touches the encryption itself.
final class Wire: ChannelDuplexHandler {
    typealias InboundIn = ByteBuffer
    typealias InboundOut = ByteBuffer
    typealias OutboundIn = ByteBuffer
    typealias OutboundOut = ByteBuffer

    /// What each side has offered for the newest keys.
    private var ourOffer: KeyExchangeOffer?
    private var theirOffer: KeyExchangeOffer?

    private enum Stage {
        case greeting
        case plain
        case encrypted
        /// The server does not follow the rules. The library decides what to do about it.
        case unframed
    }

    /// The cipher objects are made deep inside of the library, by type. This tells them where they belong.
    @TaskLocal static var current: NIOLoopBound<Wire>?

    static let tagLength = 16
    /// The library would refuse more than this, so it makes no sense to wait for it. See `SSHDriver.prepare`.
    static let largestMessage = 32 * 1024
    private static let longestPacket = largestMessage + 1024
    private static let longestPlainPacket = 256 * 1024

    weak var observer: (any WireObserver)?
    private var context: ChannelHandlerContext?
    private var stage = Stage.greeting
    private var buffer = ByteBuffer()

    /// The server said "SSH-".
    private(set) var isSSH = false
    /// What it said instead, or before. Some servers explain themselves there.
    private(set) var firstWords = ""
    private(set) var receivedAnything = false
    /// The text of the server's "disconnect" message.
    private(set) var goodbye: String?
    private(set) var isGone = false

    private var newestCipher: TappedCipher?
    private var outgoingCipher: TappedCipher?
    /// Between our KEXINIT and our NEWKEYS nothing else may be sent.
    private(set) var isRenewingKeys = false

    /// Set before a login request "none": it goes out as "keyboard-interactive".
    var sendsInteractiveRequest = false
    private var isInteractive = false
    private var unansweredKeepAlives = 0

    // MARK: Channel handler

    func handlerAdded(context: ChannelHandlerContext) { self.context = context }

    func handlerRemoved(context: ChannelHandlerContext) {
        self.context = nil
        newestCipher = nil
        outgoingCipher = nil
    }

    func channelInactive(context: ChannelHandlerContext) {
        isGone = true
        context.fireChannelInactive()
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        var new = unwrapInboundIn(data)
        receivedAnything = true
        observer?.wireReceivedSomething()
        if buffer.readableBytes == 0 { buffer = new } else { buffer.writeBuffer(&new) }
        while let piece = nextPiece() {
            pass(piece, context: context)
        }
        if buffer.readableBytes == 0 {
            buffer = ByteBuffer()
        } else if buffer.readerIndex > 64 * 1024 {
            buffer.discardReadBytes()
        }
    }

    private func pass(_ piece: ByteBuffer, context: ChannelHandlerContext) {
        Wire.$current.withValue(NIOLoopBound(self, eventLoop: context.eventLoop)) {
            context.fireChannelRead(wrapInboundOut(piece))
            // After every packet, so that what it caused is done before the next one arrives.
            context.fireChannelReadComplete()
        }
    }

    func channelReadComplete(context: ChannelHandlerContext) {
        // Done in `pass`, for every packet.
    }

    func write(context: ChannelHandlerContext, data: NIOAny, promise: EventLoopPromise<Void>?) {
        if outgoingCipher == nil, ourOffer == nil { noteOffer(unwrapOutboundIn(data)) }
        context.write(data, promise: promise)
    }

    /// Before there are keys our messages do not come by a cipher, so the first offer is read here.
    private func noteOffer(_ data: ByteBuffer) {
        var bytes = data.readableBytesView[...]
        if bytes.starts(with: "SSH-".utf8) {
            guard let end = bytes.firstIndex(of: UInt8(ascii: "\n")) else { return }
            bytes = bytes[(end + 1)...]
        }
        guard bytes.count > 6 else { return }
        ourOffer = KeyExchangeOffer(bytes.dropFirst(5))
    }

    /// The way to a common secret and the encryption that are in use. nil as long as nothing is encrypted.
    var agreement: (keyExchange: String, cipher: String)? {
        guard let outgoingCipher, let way = KeyExchangeOffer.agreed(client: ourOffer, server: theirOffer) else { return nil }
        return (way, type(of: outgoingCipher).cipherName)
    }

    // MARK: Cutting the stream into packets

    private func nextPiece() -> ByteBuffer? {
        switch stage {
        case .greeting:
            guard let end = buffer.readableBytesView.firstIndex(of: UInt8(ascii: "\n")) else {
                // The library limits the length of a line, let it see what is there.
                if buffer.readableBytes > 8192 { stage = .unframed }
                return buffer.readableBytes > 8192 ? takeAll() : nil
            }
            guard let line = buffer.readSlice(length: end - buffer.readerIndex + 1) else { return nil }
            let text = String(buffer: line)
            if text.hasPrefix("SSH-") {
                isSSH = true
                stage = .plain
            } else if firstWords.utf8.count < 500 {
                firstWords += text
            }
            return line
        case .plain:
            guard let packet = cutPacket(longest: Self.longestPlainPacket, tail: 0) else { return nil }
            // length (4), length of the padding (1), number of the message (1)
            switch packet.getInteger(at: packet.readerIndex + 5, as: UInt8.self) {
            case SSHMessageNumber.newKeys: stage = .encrypted
            case SSHMessageNumber.keyExchangeInit: theirOffer = KeyExchangeOffer(packet.readableBytesView.dropFirst(5))
            case SSHMessageNumber.disconnect:
                var message = packet
                message.moveReaderIndex(forwardBy: 5)
                noteGoodbye(message)
            default: break
            }
            return packet
        case .encrypted:
            return cutPacket(longest: Self.longestPacket, tail: Self.tagLength)
        case .unframed:
            return takeAll()
        }
    }

    /// In "aes-gcm@openssh.com" the length of a packet is not encrypted, so it can be read here.
    private func cutPacket(longest: Int, tail: Int) -> ByteBuffer? {
        guard let length = buffer.getInteger(at: buffer.readerIndex, as: UInt32.self) else { return nil }
        guard length <= longest, length >= 2 else {
            stage = .unframed
            return takeAll()
        }
        return buffer.readSlice(length: 4 + Int(length) + tail)
    }

    private func takeAll() -> ByteBuffer? {
        guard buffer.readableBytes > 0 else { return nil }
        defer { buffer = ByteBuffer() }
        return buffer
    }

    // MARK: Called by the ciphers

    func madeCipher(_ cipher: TappedCipher) { newestCipher = cipher }

    /// A message from the server. Returns what the library gets to see.
    func received(_ message: ByteBuffer) -> ByteBuffer {
        observer?.wireReceivedMessage()
        switch message.getInteger(at: message.readerIndex, as: UInt8.self) {
        case SSHMessageNumber.disconnect:
            noteGoodbye(message)
        case SSHMessageNumber.keyExchangeInit:
            theirOffer = KeyExchangeOffer(message.readableBytesView)
        case SSHMessageNumber.loginFailure:
            isInteractive = false
            var body = message
            body.moveReaderIndex(forwardBy: 1)
            let names = body.readSSHText() ?? ""
            let partial = body.readInteger(as: UInt8.self) ?? 0
            observer?.wire(
                failedLogin: LoginFailure(
                    methods: names.split(separator: ",").map(String.init), partial: partial != 0))
        case SSHMessageNumber.loginQuestions:
            if isInteractive, let questions = Self.questions(in: message) {
                observer?.wire(asks: questions)
            } else {
                observer?.wireWantsNewPassword()
            }
            return Self.nothing
        case SSHMessageNumber.requestSuccess, SSHMessageNumber.requestFailure:
            // We never send any other request of this kind.
            if unansweredKeepAlives > 0 {
                unansweredKeepAlives -= 1
                return Self.nothing
            }
        default: break
        }
        return message
    }

    /// A message to the server, before it is encrypted. Returns another one if it is to be replaced.
    func sending(_ message: ByteBuffer, with cipher: TappedCipher) -> ByteBuffer? {
        outgoingCipher = cipher
        switch message.getInteger(at: message.readerIndex, as: UInt8.self) {
        case SSHMessageNumber.keyExchangeInit:
            isRenewingKeys = true
            ourOffer = KeyExchangeOffer(message.readableBytesView)
        case SSHMessageNumber.newKeys:
            // This one still goes out with the old key, everything after it with the new one.
            outgoingCipher = newestCipher
            isRenewingKeys = false
            context?.eventLoop.assumeIsolated().execute { [weak self] in self?.observer?.wireMaySendAgain() }
        case SSHMessageNumber.loginRequest where sendsInteractiveRequest:
            sendsInteractiveRequest = false
            var body = message
            body.moveReaderIndex(forwardBy: 1)
            guard let user = body.readSSHText() else { return nil }
            isInteractive = true
            var request = ByteBuffer()
            request.writeInteger(SSHMessageNumber.loginRequest)
            request.writeSSHText(user)
            request.writeSSHText("ssh-connection")
            request.writeSSHText("keyboard-interactive")
            request.writeSSHText("")  // language
            request.writeSSHText("")  // preferred ways, the server decides
            return request
        default: break
        }
        return nil
    }

    // MARK: Messages of our own

    func answer(_ answers: [String]) {
        var message = ByteBuffer()
        message.writeInteger(SSHMessageNumber.loginAnswers)
        message.writeInteger(UInt32(answers.count))
        for answer in answers { message.writeSSHText(answer) }
        send(message)
    }

    func sendKeepAlive() {
        var message = ByteBuffer()
        message.writeInteger(SSHMessageNumber.globalRequest)
        message.writeSSHText("keepalive@openssh.com")
        message.writeInteger(UInt8(1))  // please answer
        if send(message) { unansweredKeepAlives += 1 }
    }

    /// Says goodbye, so that the server does not have to wait for a dead connection.
    func sendGoodbye() {
        var message = ByteBuffer()
        message.writeInteger(SSHMessageNumber.disconnect)
        message.writeInteger(UInt32(11))  // by application
        message.writeSSHText("disconnected by user")
        message.writeSSHText("")
        send(message)
    }

    /// Only works once the connection is encrypted and while the keys are not being renewed.
    ///
    /// The library does not learn about these packets, so its own count of packets is behind. That count
    /// takes no part in AES-GCM, the only encryption in use here (the counter for that is in the cipher object).
    @discardableResult
    private func send(_ message: ByteBuffer) -> Bool {
        guard let context, let outgoingCipher, !isRenewingKeys, !isGone else { return false }
        var packet = TappedCipher.packet(around: message)
        do {
            try outgoingCipher.inner.encryptPacket(&packet, sequenceNumber: 0)
        } catch {
            return false
        }
        context.writeAndFlush(wrapOutboundOut(packet), promise: nil)
        return true
    }

    // MARK: Reading messages

    /// SSH_MSG_IGNORE with nothing in it.
    private static let nothing = ByteBuffer(bytes: [SSHMessageNumber.ignore, 0, 0, 0, 0])

    private func noteGoodbye(_ message: ByteBuffer) {
        var body = message
        body.moveReaderIndex(forwardBy: 1)
        guard body.readInteger(as: UInt32.self) != nil, let text = body.readSSHText() else { return }
        goodbye = text.harmless(limit: 300)
    }

    static func questions(in message: ByteBuffer) -> LoginQuestions? {
        var body = message
        body.moveReaderIndex(forwardBy: 1)
        guard let title = body.readSSHText(), let instruction = body.readSSHText(), body.readSSHBytes() != nil,
            let count = body.readInteger(as: UInt32.self), count <= 32
        else { return nil }
        var prompts: [LoginPrompt] = []
        for _ in 0..<count {
            guard let text = body.readSSHText(), let echo = body.readInteger(as: UInt8.self) else { return nil }
            prompts.append(LoginPrompt(text: text.harmless(limit: 500), isSecret: echo == 0))
        }
        return LoginQuestions(
            title: title.harmless(limit: 500), instruction: instruction.harmless(limit: 2000), prompts: prompts)
    }
}
