import Foundation
import RuzzhoundCore
import Network

/// Opens a connection to a reserved address that leads nowhere. A working filter catches it and reports so in its status.
enum SelfTest {
    static func run() async {
        let connection = NWConnection(host: .init(Identity.selfTestAddress), port: 443, using: .tcp)
        connection.start(queue: .global())
        // The filter decides within milliseconds. There is no answer to wait for.
        try? await Task.sleep(for: .milliseconds(400))
        connection.cancel()
    }
}
