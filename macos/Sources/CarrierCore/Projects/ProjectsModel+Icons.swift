import CoreGraphics
import Foundation

// The icon of a project: its colour, its mark or an image of its own. The host keeps the image (`setProjectIconImage`, `getProjectIconImage`), so any host can have one; the app only makes the picture
// small enough to send (`ProjectIconImage.fitting`).

extension ProjectsModel {
    /// Sets or clears the project's icon colour; the host clears an image it has (a colour or a mark replaces the picture), keeping every other key.
    @discardableResult public func setIconColor(_ color: ProjectColor?, path: String) async -> Bool {
        await send(.updateIcon(path: path, color: FieldChange(color?.rawValue), clearImage: true)) != nil
    }

    /// Sets or clears the project's icon mark, clearing any image.
    @discardableResult public func setIconMark(_ mark: AppIcon?, path: String) async -> Bool {
        await send(.updateIcon(path: path, mark: FieldChange(mark?.rawValue), clearImage: true)) != nil
    }

    /// Clears the project's icon colour, mark and image, keeping every other key of the entry.
    @discardableResult public func resetIcon(path: String) async -> Bool {
        await send(.updateIcon(path: path, color: .clear, mark: .clear, clearImage: true)) != nil
    }

    /// Makes the image at `sourceURL` small enough (at most 32 KiB, PNG or JPEG) and sends it as the project's icon; the host clears the colour and the mark and deletes the previous image.
    /// False when the file is not an image or cannot be made to fit: `failure` says so in words.
    @discardableResult public func setIconImage(from sourceURL: URL, path: String) async -> Bool {
        await sendIconImage(path: path) { try ProjectIconImage.fitting(contentsOf: sourceURL) }
    }

    /// As `setIconImage(from:path:)` for an image that is already drawn (a file ImageIO cannot read, which the app rasterises).
    @discardableResult public func setIconImage(cgImage image: CGImage, path: String) async -> Bool {
        await sendIconImage(path: path) { try ProjectIconImage.fitting(image) }
    }

    private func sendIconImage(path: String, make: () throws -> ProjectIconImage) async -> Bool {
        let image: ProjectIconImage
        do { image = try make() } catch {
            failure = (error as? ProjectIconStoreError)?.words(bundle: bundle, locale: locale) ?? Copy.projectsImageNotSaved(reason: error.localizedDescription, bundle: bundle, locale: locale)
            return false
        }
        return await perform { try await host.setProjectIconImage(path: path, image: image) } != nil
    }
}
