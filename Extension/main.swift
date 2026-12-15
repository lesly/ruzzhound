import Foundation
import NetworkExtension

let service = ControlService()
service.start()
NEProvider.startSystemExtensionMode()
dispatchMain()
