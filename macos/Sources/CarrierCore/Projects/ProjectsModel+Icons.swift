import CoreGraphics
import Foundation

// The icon of a project: its colour, its mark or an image of its own (the image is a file of the Carrier folder of this Mac, so only a host on this Mac can have one: `hostIsHere`).

extension ProjectsModel {
    /// Sets or clears the project's icon colour, clearing any image and deleting its copy while keeping every other key.
    @discardableResult public func setIconColor(_ color: ProjectColor?, path: String) async -> Bool {
        await editIconClearingImage(path: path, changes: ["color": ConfigValue(color?.rawValue)])
    }

    /// Sets or clears the project's icon mark, clearing any image and deleting its copy while keeping every other key.
    @discardableResult public func setIconMark(_ mark: AppIcon?, path: String) async -> Bool {
        await editIconClearingImage(path: path, changes: ["mark": ConfigValue(mark?.rawValue)])
    }

    /// Clears the project's icon colour, mark and image, deleting any copied image file while keeping every other key of the entry.
    @discardableResult public func resetIcon(path: String) async -> Bool {
        await editIconClearingImage(path: path, changes: ["color": .remove, "mark": .remove])
    }

    /// Copies and reduces the image at `sourceURL` into `project-icons`, points `icon.image` at it, and deletes any previous copy.
    @discardableResult public func setIconImage(from sourceURL: URL, path: String) async -> Bool {
        await saveIconImage(path: path) { try $0.save(from: sourceURL) }
    }

    /// Scales and saves `image` into `project-icons`, points `icon.image` at it, and deletes any previous copy.
    @discardableResult public func setIconImage(cgImage image: CGImage, path: String) async -> Bool {
        await saveIconImage(path: path) { try $0.save(cgImage: image) }
    }

    /// The copy of an icon image goes only when the reply says the change was saved, and only when no other project names it.
    func editIconClearingImage(path: String, changes: [String: ConfigValue]) async -> Bool {
        let previousImage = rows.first { $0.path == path }?.iconImage
        let others = rows
        guard await send(.editIcon(path: path, changes: changes.merging(["image": .remove]) { $1 })) != nil else { return false }
        if let previousImage, others.contains(where: { $0.path != path && $0.iconImage == previousImage }) == false { imageStore?.delete(previousImage) }
        return true
    }

    func saveIconImage(path: String, save: (ProjectIconStore) throws -> String) async -> Bool {
        // the copy goes into the Carrier folder of this Mac, which the host's is only when the host is this Mac
        guard let imageStore else {
            failure = Copy.projectsImageOnlyHere(bundle: bundle, locale: locale)
            return false
        }
        let others = rows
        let previous = rows.first { $0.path == path }?.iconImage
        let name: String
        do { name = try save(imageStore) } catch {
            failure = (error as? ProjectIconStoreError)?.words(bundle: bundle, locale: locale) ?? Copy.projectsImageNotSaved(reason: error.localizedDescription, bundle: bundle, locale: locale)
            return false
        }
        guard await send(.editIcon(path: path, changes: ["image": .text(name)])) != nil else {
            imageStore.delete(name)
            return false
        }
        if let previous, previous != name, others.contains(where: { $0.path != path && $0.iconImage == previous }) == false { imageStore.delete(previous) }
        return true
    }
}
