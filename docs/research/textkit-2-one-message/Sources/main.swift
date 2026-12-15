import AppKit

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
func value(_ flag: String) -> String? { args.drop { $0 != flag }.dropFirst().first }

// swift run -c release SpikeTextKit2 shot out.png [--dark] [--select] [--hover]
// swift run -c release SpikeTextKit2 check
// swift run -c release SpikeTextKit2 bench <today|views|shared> [n]
// swift run -c release SpikeTextKit2 bench stream <kind> <chars>

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
MainActor.assumeIsolated {
    switch args.dropFirst().first {
    case "shot": runShot()
    case "check": runChecks()
    case "bench": runBench()
    default: print("usage: SpikeTextKit2 shot out.png [--dark] [--select] [--hover] | check | bench <today|views|shared> [n] | bench stream <kind> <chars>")
    }
}
