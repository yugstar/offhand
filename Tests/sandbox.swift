import Foundation

// Signed like the app, it tries to go online. macOS must refuse; without the app's signing the same program gets through.
var address = sockaddr_in()
address.sin_family = sa_family_t(AF_INET)
address.sin_port = UInt16(443).bigEndian
inet_pton(AF_INET, "1.1.1.1", &address.sin_addr)
let line = socket(AF_INET, SOCK_STREAM, 0)
let result = withUnsafePointer(to: &address) {
    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(line, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
}
print(result == 0 ? "online" : "refused: \(String(cString: strerror(errno)))")
