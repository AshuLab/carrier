import CarrierCore
import CarrierUI
import SwiftUI

/// The popover of the Snooze button: when to bring the session back, as a list (each option with the hour it brings it back) and, under it,
/// Custom…, which swaps the list for a date and an hour to pick. Choosing a time calls `pick` with it and closes the popover.
struct SnoozeMenu: View {
    let pick: (Date) -> Void
    @State private var custom = false
    @State private var date = Date()
    /// The clock as the picker last read it: what turns the Snooze button off.
    @State private var now = Date()

    var body: some View {
        Group {
            if custom { picker } else { list }
        }
        .padding(Tokens.Space.s6)
    }

    private var list: some View {
        // the options are read when the popover opens: "this evening" is not offered once it is past six
        let now = Date()
        return VStack(alignment: .leading, spacing: Tokens.Space.s1) {
            ForEach(snoozeOffers(now: now), id: \.option) { offer in
                Button { pick(offer.date) } label: {
                    HStack(spacing: Tokens.Space.s16) {
                        Text(offer.option.title())
                        Spacer(minLength: 0)
                        Text(snoozeMenuTime(offer.date, now: now)).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(HoverFillButtonStyle(radius: Tokens.Radius.small))
            }
            Divider().padding(.vertical, Tokens.Space.s2)
            Button {
                // tomorrow morning is where most people start from
                date = snoozeDate(.tomorrow, now: now) ?? now
                custom = true
            } label: {
                Text(Copy.snoozeCustom()).padding(.horizontal, Tokens.Space.s8).padding(.vertical, Tokens.Space.s5).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(HoverFillButtonStyle(radius: Tokens.Radius.small))
        }
        .scaledFont(13)
        .frame(width: 230)
    }

    /// The day on a calendar and the hour in a field under it: the graphical style with both draws a calendar and an analog clock side by side,
    /// which does not fit the popover.
    private var picker: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            Text(Copy.snoozeMenuTitle()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            DatePicker(Copy.snoozeDay(), selection: $date, in: Date()..., displayedComponents: .date)
                .datePickerStyle(.graphical).labelsHidden()
            HStack {
                DatePicker(Copy.snoozeHour(), selection: $date, in: Date()..., displayedComponents: .hourAndMinute)
                    .datePickerStyle(.field).labelsHidden()
                Spacer(minLength: 0)
                // today with an hour that has passed is not a time to come back at; the clock is read again when it is pressed, since the minute
                // that was picked can pass while the popover is open, and then the popover stays and the button is off
                Button(Copy.snoozeCustomConfirm()) { if date > Date() { pick(date) } else { now = Date() } }
                    .keyboardShortcut(.defaultAction).disabled(date <= now).help(date <= now ? Copy.snoozeCustomPast() : "")
            }
        }
        .padding(Tokens.Space.s6)
        .frame(width: 250)
    }
}
