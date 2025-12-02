import Foundation
import CryptoKit

/// Represents an extracted image from note HTML
struct ExtractedImage: Sendable {
    let filename: String
    let data: Data
    let mimeType: String
}

/// Result of processing images in HTML
struct ImageProcessingResult: Sendable {
    let processedHTML: String
    let images: [ExtractedImage]
}

/// Processes note HTML to extract embedded images
/// Converts base64 data URIs to file references for Walrus publishing
struct ImageProcessor {

    /// Process HTML to extract images and replace data URIs with file paths
    /// - Parameters:
    ///   - html: The original HTML with embedded data URIs
    ///   - imagePathPrefix: Path prefix for image references (e.g., "../images/")
    /// - Returns: Processed HTML and array of extracted images
    func processImages(in html: String, imagePathPrefix: String = "../images/") -> ImageProcessingResult {
        var processedHTML = html
        var images: [ExtractedImage] = []

        // Match data URIs in img src attributes
        // Pattern: src="data:image/[type];base64,[data]"
        let pattern = #"src\s*=\s*["\']data:image/([a-zA-Z]+);base64,([^"\']+)["\']"#

        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return ImageProcessingResult(processedHTML: html, images: [])
        }

        let range = NSRange(html.startIndex..., in: html)
        let matches = regex.matches(in: html, options: [], range: range)

        // Process matches in reverse order to preserve string positions
        for match in matches.reversed() {
            guard match.numberOfRanges >= 3 else { continue }

            // Extract MIME type (e.g., "png", "jpeg")
            guard let typeRange = Range(match.range(at: 1), in: html),
                  let dataRange = Range(match.range(at: 2), in: html),
                  let fullRange = Range(match.range, in: html) else {
                continue
            }

            let mimeType = String(html[typeRange])
            let base64String = String(html[dataRange])

            // Decode base64 data
            guard let imageData = Data(base64Encoded: base64String, options: .ignoreUnknownCharacters) else {
                continue
            }

            // Generate unique filename based on content hash
            let hash = SHA256.hash(data: imageData)
            let hashString = hash.prefix(16).map { String(format: "%02x", $0) }.joined()
            let extension_ = mimeTypeToExtension(mimeType)
            let filename = "\(hashString).\(extension_)"

            // Create extracted image
            let image = ExtractedImage(
                filename: filename,
                data: imageData,
                mimeType: "image/\(mimeType)"
            )
            images.append(image)

            // Replace data URI with file path
            let newSrc = "src=\"\(imagePathPrefix)\(filename)\""
            processedHTML.replaceSubrange(fullRange, with: newSrc)
        }

        return ImageProcessingResult(processedHTML: processedHTML, images: images)
    }

    /// Also handle object/embed tags which Apple Notes sometimes uses
    func processAllEmbeddedContent(in html: String, imagePathPrefix: String = "../images/") -> ImageProcessingResult {
        // First process img tags
        var result = processImages(in: html, imagePathPrefix: imagePathPrefix)

        // Apple Notes may also use object tags for some content
        // Process those too if present
        result = processObjectTags(in: result.processedHTML, existingImages: result.images, imagePathPrefix: imagePathPrefix)

        return result
    }

    private func processObjectTags(in html: String, existingImages: [ExtractedImage], imagePathPrefix: String) -> ImageProcessingResult {
        var processedHTML = html
        var images = existingImages

        // Pattern for object tags with data URIs
        let pattern = #"<object[^>]*data\s*=\s*["\']data:image/([a-zA-Z]+);base64,([^"\']+)["\'][^>]*>[^<]*</object>"#

        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else {
            return ImageProcessingResult(processedHTML: html, images: existingImages)
        }

        let range = NSRange(html.startIndex..., in: html)
        let matches = regex.matches(in: html, options: [], range: range)

        for match in matches.reversed() {
            guard match.numberOfRanges >= 3 else { continue }

            guard let typeRange = Range(match.range(at: 1), in: html),
                  let dataRange = Range(match.range(at: 2), in: html),
                  let fullRange = Range(match.range, in: html) else {
                continue
            }

            let mimeType = String(html[typeRange])
            let base64String = String(html[dataRange])

            guard let imageData = Data(base64Encoded: base64String, options: .ignoreUnknownCharacters) else {
                continue
            }

            let hash = SHA256.hash(data: imageData)
            let hashString = hash.prefix(16).map { String(format: "%02x", $0) }.joined()
            let extension_ = mimeTypeToExtension(mimeType)
            let filename = "\(hashString).\(extension_)"

            let image = ExtractedImage(
                filename: filename,
                data: imageData,
                mimeType: "image/\(mimeType)"
            )
            images.append(image)

            // Replace object tag with img tag
            let newImg = "<img src=\"\(imagePathPrefix)\(filename)\" alt=\"\">"
            processedHTML.replaceSubrange(fullRange, with: newImg)
        }

        return ImageProcessingResult(processedHTML: processedHTML, images: images)
    }

    private func mimeTypeToExtension(_ mimeType: String) -> String {
        switch mimeType.lowercased() {
        case "jpeg", "jpg":
            return "jpg"
        case "png":
            return "png"
        case "gif":
            return "gif"
        case "webp":
            return "webp"
        case "heic":
            return "heic"
        case "tiff", "tif":
            return "tiff"
        case "bmp":
            return "bmp"
        default:
            return "png"
        }
    }
}
