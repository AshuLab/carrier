#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// A made-up sentence or word in the language of the app, so that what a component does with words can be seen.
func sample(_ which: Copy.PieceSample) -> String { Copy.pieceSample(which: which) }

/// A component the window lists, by the name of its type.
enum ComponentPage: String, CaseIterable, Identifiable {
    case button = "CarrierButtonStyle"
    case buttonGroup = "CarrierButtonGroup"
    case emptyStateView = "EmptyStateView"
    case alertView = "AlertView"
    case badge = "Badge"
    case avatar = "Avatar"
    case settingsGroup = "SettingsGroup"
    case foldCard = "FoldCard"
    case messageFooter = "MessageFooter"
    case suggestionList = "SuggestionList"
    case approvalCard = "ApprovalCardView"
    case queuedMessageBar = "QueuedMessageBar"
    case attachmentRow = "AttachmentRow"
    case attachmentChip = "AttachmentChip"
    case pastedTextCard = "PastedTextCard"
    case dockNotice = "DockNotice"
    case statusCapsule = "StatusCapsule"
    case composerSurface = "ComposerSurface"
    case phoneMessageBox = "PhoneMessageBox"
    case composerChip = "ComposerChip"
    case quote = "Quote"
    case replyPill = "ReplyPillView"
    case historyRail = "HistoryRail"
    case sendButton = "SendButton"

    var id: Self { self }
    var name: String { rawValue }
    /// The page is a native `Form`, as Settings draws its own: it scrolls by itself and takes the whole panel.
    var isForm: Bool { self == .settingsGroup }
}

/// The variants of one component, with made-up words, each under the parameters that make it.
struct ComponentVariants: View {
    let page: ComponentPage

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s32) {
            switch page {
            case .button: ComponentButtonVariants()
            case .buttonGroup: ComponentButtonGroupVariants()
            case .emptyStateView: ComponentEmptyStateVariants()
            case .alertView: ComponentAlertVariants()
            case .badge: ComponentBadgeVariants()
            case .avatar: ComponentAvatarVariants()
            case .settingsGroup: ComponentSettingsGroupVariants()
            case .foldCard: ComponentFoldCardVariants()
            case .messageFooter: ComponentMessageFooterVariants()
            case .suggestionList: ComponentSuggestionListVariants()
            case .approvalCard: ComponentApprovalCardVariants()
            case .queuedMessageBar: ComponentQueuedMessageBarVariants()
            case .attachmentRow: ComponentAttachmentRowVariants()
            case .attachmentChip: ComponentAttachmentChipVariants()
            case .pastedTextCard: ComponentPastedTextCardVariants()
            case .dockNotice: ComponentDockNoticeVariants()
            case .statusCapsule: ComponentStatusCapsuleVariants()
            case .composerSurface: ComponentComposerSurfaceVariants()
            case .phoneMessageBox: ComponentPhoneMessageBoxVariants()
            case .composerChip: ComponentComposerChipVariants()
            case .quote: ComponentQuoteVariants()
            case .replyPill: ComponentReplyPillVariants()
            case .historyRail: ComponentHistoryRailVariants()
            case .sendButton: ComponentSendButtonVariants()
            }
        }
    }
}
#endif
