//
// String-AbsoluteLinks.swift
// Ignite
// https://www.github.com/twostraws/Ignite
// See LICENSE for license information.
//

import Foundation

extension String {
    /// Converts links and image sources from relative links to absolute.
    /// - Parameter url: The base URL, which is usually your web domain.
    /// - Returns: The adjusted string, where all relative links are absolute.
    func makingAbsoluteLinks(relativeTo url: URL) -> String {
        var absolute = self

        // Fix images.
        absolute.replace(#/src="(?<path>\/[^"]+)/#) { match in
            let fullURL = absoluteURL(for: match.output.path, relativeTo: url)
            return "src=\"\(fullURL)"
        }

        // Fix links.
        absolute.replace(#/href="(?<path>\/[^"]+)/#) { match in
            let fullURL = absoluteURL(for: match.output.path, relativeTo: url)
            return "href=\"\(fullURL)"
        }

        return absolute
    }

    /// Appends one relative link to a base URL.
    /// - Parameters:
    ///   - link: The relative link, which can include a query and a fragment.
    ///   - url: The base URL, which is usually your web domain.
    /// - Returns: The absolute URL, keeping the query, the fragment and any percent-encoding.
    private func absoluteURL(for link: Substring, relativeTo url: URL) -> String {
        // Only append the path as a path, because "?" and "#" would be percent-encoded there.
        let pathEnd = link.firstIndex { $0 == "?" || $0 == "#" } ?? link.endIndex
        let fullPath = url.appending(path: String(link[..<pathEnd])).absoluteString

        // Appending also encodes "%", so restore the escapes that were already in the link.
        return fullPath.replacing(#/%25(?<code>[0-9A-Fa-f]{2})/#) { "%\($0.output.code)" } + link[pathEnd...]
    }
}
