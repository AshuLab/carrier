import CarrierCore
import CarrierUI
import SwiftUI

// What each screen of the shared sheet puts in the one frame they share, and how the sheet goes from one to another. The frame keeps the closures it was first given (the field's above
// all), so what a key or a button does is asked of the screen the sheet is on when it happens, never fixed when the screen was drawn.

extension AddProjectSheet {
    // MARK: Moving

    func show(_ screen: ProjectSheetScreen) {
        hint = nil
        screens.go(to: screen)
        fieldFocused = true
    }

    /// Back and Escape: the screen above this one.
    func goBack() {
        guard let parent = screens.current.parent else { return }
        problem = nil
        show(parent)
    }

    /// Escape: the field is cleared first, then the sheet goes back, and from the list it closes.
    func escape() {
        switch screens.current {
        case .list: if query.isEmpty { dismiss() } else { query = "" }
        case .newProject: goBack()
        case .folders(let browsing): if browsing.model.filter.isEmpty { goBack() } else { browsing.model.filter = "" }
        }
    }

    // MARK: The field

    var screenTitle: String {
        switch screens.current {
        case .list: mode.title()
        case .newProject: Copy.projectsNewTitle()
        case .folders(let browsing): browsing.purpose.title()
        }
    }

    func field(_ proxy: ScrollViewProxy) -> PickerField {
        var prompt = mode.fieldPlaceholder()
        var label = mode.title()
        var icon = AppIcon.search
        var invalid = false
        switch screens.current {
        case .list: break
        case .newProject: (prompt, label, icon, invalid) = (Copy.projectsNewFieldPlaceholder(), Copy.projectsNewNameLabel(), .folderPlus, form.problem(check: nameCheck) != nil)
        case .folders(let browsing): (prompt, label) = (browsing.purpose.placeholder(), Copy.projectsBrowseFilter())
        }
        return PickerField(
            text: fieldText, prompt: prompt, label: label, icon: icon, invalid: invalid, focus: $fieldFocused, submit: submitField,
            step: { step in
                switch screens.current {
                case .list: return move(step, proxy: proxy)
                case .newProject: return .ignored
                case .folders(let browsing):
                    press(step < 0 ? .up : .down, in: browsing)
                    return .handled
                }
            })
    }

    /// What is typed: the list's query, the new project's name or the browser's filter.
    private var fieldText: Binding<String> {
        Binding(
            get: {
                switch screens.current {
                case .list: query
                case .newProject: form.name
                case .folders(let browsing): browsing.model.filter
                }
            },
            set: { text in
                switch screens.current {
                case .list: query = text
                case .newProject: form.name = text
                case .folders(let browsing): browsing.model.filter = text
                }
            })
    }

    /// Return, and the accent button on the screens that have one.
    func submitField() {
        switch screens.current {
        case .list: submit()
        case .newProject: createProject()
        case .folders(let browsing): choose(browsing)
        }
    }

    var primary: PickerPrimary? {
        switch screens.current {
        case .list: nil
        case .newProject:
            PickerPrimary(
                title: mode.actsAtOnce ? Copy.projectsCreate() : Copy.projectsUseThisProject(), enabled: form.canCreate(check: nameCheck) && making == false, action: submitField)
        case .folders(let browsing):
            PickerPrimary(
                title: browsing.purpose.primaryTitle(folder: browsing.model.chosenName),
                enabled: browsing.model.chosen != nil && browsing.refusal(carrierFolder: model.carrierFolder) == nil, action: submitField)
        }
    }
}
