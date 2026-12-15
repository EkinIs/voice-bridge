import Foundation
import Security
import CryptoKit

@objc protocol RelayCommands {
    func savedAddress(_ reply: @escaping (String) -> Void)
    func setRunning(_ start: Bool, reply: @escaping (Bool) -> Void)
}

enum RelayControl {
    static let label = "tr.voicebridge.relay.control"
    static let service = "system/tr.voicebridge.relay"
    static let base = "/Library/PrivilegedHelperTools/tr.voicebridge.relay/"
    static let app = "/Applications/Voice Bridge.app/Contents/MacOS/VoiceBridge"
    static let tool = base + "control"
    static let plist = "/Library/LaunchDaemons/" + label + ".plist"
    static let fm = FileManager.default

    static func trusted(_ path: String, directory: Bool = false) -> Bool {
        var s = stat()
        return lstat(path, &s) == 0 && s.st_uid == 0 && s.st_mode & 0o022 == 0 &&
            (s.st_mode & S_IFMT) == (directory ? S_IFDIR : S_IFREG)
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func receiptHash() -> String? {
        guard let receipt = NSDictionary(contentsOfFile: base + "receipt.plist"),
              receipt["Package"] as? String == "tr.voicebridge.relay.v1" else { return nil }
        return receipt["AppSHA256"] as? String
    }

    // Match the running, hardened binary, not an identifier that others could reuse.
    static func requirement() -> String? {
        var code: SecCode?
        var info: CFDictionary?
        var binary: SecStaticCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &binary) == errSecSuccess, let binary,
              SecCodeCopySigningInformation(binary, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let hash = (info as NSDictionary?)?[kSecCodeInfoUnique] as? Data, hash.count == 20 else { return nil }
        return "cdhash H\"" + hash.map { String(format: "%02x", $0) }.joined() + "\""
    }

    static func launch(_ args: [String]) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        p.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run(); p.waitUntilExit(); return p.terminationStatus == 0 }
        catch { return false }
    }

    static func register(uid: uid_t) throws {
        guard geteuid() == 0, uid >= 501, uid != 65534, getpwuid(uid) != nil,
              trusted(String(base.dropLast()), directory: true), trusted(base + "receipt.plist"),
              trusted(app), let data = fm.contents(atPath: app), digest(data) == receiptHash()
        else { throw CocoaError(.fileReadNoPermission) }
        let fd = open(base + ".ui-update.lock", O_CREAT | O_NOFOLLOW | O_RDWR, 0o600)
        guard fd >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0, digest(data) == receiptHash() else { throw CocoaError(.fileWriteUnknown) }
        let spec: [String:Any] = ["Label":label, "ProgramArguments":[tool,"--control",String(uid),digest(data)],
                                  "MachServices":[label:true], "ProcessType":"Background"]
        let payload = try PropertyListSerialization.data(fromPropertyList: spec, format:.xml, options:0)
        if fm.fileExists(atPath: plist) {
            guard trusted(plist), let old = NSDictionary(contentsOfFile: plist),
                  old["Label"] as? String == label, let args = old["ProgramArguments"] as? [String],
                  args.count == 4, args.prefix(3).elementsEqual([tool,"--control",String(uid)]),
                  !fm.fileExists(atPath:tool) || (trusted(tool) && fm.contents(atPath:tool).map(digest) == args[3]) else { throw CocoaError(.fileWriteFileExists) }
        }
        if fm.fileExists(atPath: tool) {
            guard trusted(tool), fm.fileExists(atPath: plist) else { throw CocoaError(.fileWriteFileExists) }
        }
        let target = "system/" + label
        if launch(["print",target]) {
            guard trusted(plist), launch(["bootout",target]) else { throw CocoaError(.fileWriteUnknown) }
        }
        try payload.write(to: URL(fileURLWithPath:plist), options:.atomic)
        guard chmod(plist,0o644) == 0 else { throw CocoaError(.fileWriteNoPermission) }
        try data.write(to: URL(fileURLWithPath:tool), options:.atomic)
        guard chmod(tool,0o755) == 0, launch(["bootstrap","system",plist]) else { throw CocoaError(.fileWriteUnknown) }
    }

    static func serve(uid: uid_t) -> Never {
        guard geteuid() == 0, uid >= 501, let rule = requirement(),
              let data = fm.contents(atPath: tool), digest(data) == receiptHash() else { exit(1) }
        let listener = NSXPCListener(machServiceName:label)
        let delegate = Controller(uid:uid, hash:digest(data))
        listener.setConnectionCodeSigningRequirement(rule)
        listener.delegate = delegate
        listener.resume()
        withExtendedLifetime((delegate,listener)) { dispatchMain() }
    }
}

private final class Controller: NSObject, NSXPCListenerDelegate, RelayCommands {
    let uid: uid_t
    let appDigest: String
    init(uid: uid_t, hash: String) { self.uid = uid; self.appDigest = hash }
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection c: NSXPCConnection) -> Bool {
        guard c.effectiveUserIdentifier == uid, RelayControl.receiptHash() == appDigest else { return false }
        c.exportedInterface = NSXPCInterface(with: RelayCommands.self)
        c.exportedObject = self
        c.resume()
        return true
    }
    func savedAddress(_ reply: @escaping (String) -> Void) {
        struct Config: Decodable { let ps5IP: String }
        let data = RelayControl.fm.contents(atPath: RelayControl.base + "config.json") ?? Data()
        reply((try? JSONDecoder().decode(Config.self,from:data))?.ps5IP ?? "")
    }
    func setRunning(_ start: Bool, reply: @escaping (Bool) -> Void) {
        guard RelayControl.receiptHash() == appDigest else { reply(false); return }
        reply(RelayControl.launch(start ? ["kickstart",RelayControl.service] : ["kill","SIGTERM",RelayControl.service]))
    }
}

// Complete once even if timeout, connection invalidation and reply race each other.
private final class Reply<T>: @unchecked Sendable {
    let lock = NSLock()
    var pending: CheckedContinuation<T?,Never>?
    init(_ continuation: CheckedContinuation<T?,Never>) { pending = continuation }
    func finish(_ value: T?) {
        lock.lock(); let current = pending; pending = nil; lock.unlock()
        current?.resume(returning:value)
    }
}

extension RelayControl {
    static func request<T>(_ call: @escaping (RelayCommands,@escaping (T)->Void)->Void) async -> T? {
        guard trusted(plist), trusted(tool), let rule = requirement() else { return nil }
        let c = NSXPCConnection(machServiceName:label, options:.privileged)
        defer { c.invalidate() }
        c.remoteObjectInterface = NSXPCInterface(with: RelayCommands.self)
        c.setCodeSigningRequirement(rule)
        return await withCheckedContinuation { continuation in
            let result = Reply<T>(continuation)
            c.interruptionHandler = { result.finish(nil) }
            c.invalidationHandler = { result.finish(nil) }
            c.resume()
            DispatchQueue.global().asyncAfter(deadline:.now()+6) { result.finish(nil) }
            guard let remote = c.remoteObjectProxyWithErrorHandler({ _ in result.finish(nil) }) as? RelayCommands
            else { result.finish(nil); return }
            call(remote) { result.finish($0) }
        }
    }
}
