import AppKit

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
func value(_ flag: String) -> String? { args.drop { $0 != flag }.dropFirst().first }

// swift run -c release SpikeTextKit2 shot out.png [--dark] [--select] [--hover]
// swift run -c release SpikeTextKit2 check
// swift run -c release SpikeTextKit2 bench [messages]

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
MainActor.assumeIsolated {
    switch args.dropFirst().first {
    case "shot": runShot()
    case "check": runChecks()
    case "dump": dumpFragments()
    case "bench": runBench(Int(args.dropFirst(2).first ?? "") ?? 5000)
    default: print("usage: SpikeTextKit2 shot out.png [--dark] [--select] [--hover] | check | bench [messages]")
    }
}
