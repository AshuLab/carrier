import Testing
@testable import CarrierCore

@Test func anythingElseIsNoVersion() {
    for garbage in ["", "   ", "\n", "garbage", "v", "v22", "v22.1", "v22.x.0", "vv22.0.0", "v22.0.0.1", "node: command not found", "v٢٢.٠.٠", "v-1.0.0", "v22.-1.0"] {
        #expect(parseNodeVersion(garbage) == nil, "\(garbage)")
    }
}

