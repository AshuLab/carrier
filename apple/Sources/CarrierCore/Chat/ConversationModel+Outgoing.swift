import Foundation

extension ConversationModel {
    public struct Outgoing: Equatable {
        /// What the person sent, and the last event the app had when they sent it: what the host records after it is this message's.
        public let text: String
        public let afterId: Int
        /// The change of agent the message goes with; nil when it goes to the session's own.
        public var switched: ChatEvent.Switched?

        /// Whether the event is the host's record of this message, a command's included (the host records the slash and its name).
        func isRecorded(by event: ChatEvent) -> Bool {
            event.id > afterId && event.kind == "user" && event.from == nil && event.parentCallId == nil
        }
    }
}
