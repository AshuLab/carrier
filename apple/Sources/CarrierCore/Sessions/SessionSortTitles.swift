import Foundation

// The words of the Sessions list's sorts: a segment or a row says `title`, a menu "Sort by" `menuTitle`.
extension SessionSort {
    public var title: String {
        switch self {
        case .host: Copy.sessionSortHost()
        case .workspace: Copy.sessionSortWorkspace()
        case .age: Copy.sessionSortAge()
        case .status: Copy.sessionSortStatus()
        }
    }

    public var menuTitle: String {
        switch self {
        case .host: Copy.sessionSortByHost()
        case .workspace: Copy.sessionSortByWorkspace()
        case .age: Copy.sessionSortByAge()
        case .status: Copy.sessionSortByState()
        }
    }
}
