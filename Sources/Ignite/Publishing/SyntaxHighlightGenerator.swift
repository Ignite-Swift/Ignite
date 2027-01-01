//
// SyntaxHighlightGenerator.swift
// Ignite
// https://www.github.com/twostraws/Ignite
// See LICENSE for license information.
//

import Foundation

struct SyntaxHighlightGenerator {
    var site: any Site

    /// Returns PrismJS resource paths (without `.js`) ordered so `prism-core`
    /// is always first and every transitive dependency precedes its dependents.
    func resolvedFilenames(from requested: OrderedSet<HighlighterLanguage>) -> OrderedSet<String> {
        var resolved = OrderedSet<HighlighterLanguage>()
        var visiting = Set<HighlighterLanguage>()

        func visit(_ language: HighlighterLanguage) {
            guard resolved.contains(language) == false else { return }
            guard visiting.insert(language).inserted else { return }

            if let dependency = language.dependency {
                visit(dependency)
            }

            visiting.remove(language)
            resolved.append(language)
        }

        for language in requested {
            visit(language)
        }

        var filenames = OrderedSet(["Resources/js/prism-core"])
        for language in resolved {
            filenames.append("Resources/js/\(language.resourceName)")
        }

        return filenames
    }

    func generateSyntaxHighlighters(context: PublishingContext) -> String {
        let requested = context.syntaxHighlighters.union(
            context.site.syntaxHighlighterConfiguration.languages
        )
        let filenames = resolvedFilenames(from: requested)
        var contentsList = [String]()

        for filename in filenames {
            guard let url = Bundle.module.url(forResource: filename, withExtension: "js") else {
                context.addError(.missingSyntaxHighlighter(filename))
                continue
            }

            guard let contents = try? String(contentsOf: url) else {
                context.addError(.failedToLoadSyntaxHighlighter(filename))
                continue
            }

            contentsList.append(contents)
        }

        return contentsList.joined(separator: "\n")
    }
}
