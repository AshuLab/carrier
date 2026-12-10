import Testing
@testable import CarrierCore

@Test func nodePrintsVAndThreeNumbers() {
    #expect(parseNodeVersion("v22.0.0\n") == NodeVersion(major: 22, minor: 0, patch: 0))
    #expect(parseNodeVersion("v26.12.0") == NodeVersion(major: 26, minor: 12, patch: 0))
    #expect(parseNodeVersion("22.3.1") == NodeVersion(major: 22, minor: 3, patch: 1))
    #expect(parseNodeVersion("  v21.9.0  \nignored") == NodeVersion(major: 21, minor: 9, patch: 0))
    #expect(parseNodeVersion("v23.0.0-nightly20240101") == NodeVersion(major: 23, minor: 0, patch: 0))
}

@Test func anythingElseIsNoVersion() {
    for garbage in ["", "   ", "\n", "garbage", "v", "v22", "v22.1", "v22.x.0", "vv22.0.0", "v22.0.0.1", "node: command not found", "v٢٢.٠.٠", "v-1.0.0", "v22.-1.0"] {
        #expect(parseNodeVersion(garbage) == nil, "\(garbage)")
    }
}

@Test func theEngineNeedsNode22OrNewer() {
    #expect(nodeMinimumMajor == 22)
    #expect(NodeVersion(major: 22).isSupported)
    #expect(NodeVersion(major: 26, minor: 12).isSupported)
    #expect(NodeVersion(major: 21, minor: 9).isSupported == false)
    #expect(NodeVersion(major: 20, minor: 11, patch: 1).isSupported == false)
    #expect(NodeVersion(major: 22, minor: 3, patch: 1).text == "22.3.1")
}
