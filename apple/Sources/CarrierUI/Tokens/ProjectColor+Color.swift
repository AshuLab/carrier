import CarrierCore
import SwiftUI

extension ProjectColor {
    /// Muted hues chosen to match `ProjectIcon.palette` so white initials and marks keep readable contrast in both light and dark appearances.
    public var color: Color {
        switch self {
        case .red: Color(Tokens.ProjectColor.red)
        case .orange: Color(Tokens.ProjectColor.orange)
        case .yellow: Color(Tokens.ProjectColor.yellow)
        case .green: Color(Tokens.ProjectColor.green)
        case .teal: Color(Tokens.ProjectColor.teal)
        case .blue: Color(Tokens.ProjectColor.blue)
        case .purple: Color(Tokens.ProjectColor.purple)
        case .pink: Color(Tokens.ProjectColor.pink)
        }
    }
}
