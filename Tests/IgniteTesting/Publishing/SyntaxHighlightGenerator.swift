//
// SyntaxHighlightGenerator.swift
// Ignite
// https://www.github.com/twostraws/Ignite
// See LICENSE for license information.
//

import Foundation
import Testing

#if canImport(JavaScriptCore)
import JavaScriptCore
#endif

@testable import Ignite

/// A minimal site configured with explicit syntax highlighting languages.
private struct HighlighterTestSite: Site {
    var name = "Highlighter Test"
    var url = URL(static: "https://www.example.com")
    var homePage = TestPage()
    var layout = EmptyLayout()
    var syntaxHighlighterConfiguration: SyntaxHighlighterConfiguration

    init(languages: [HighlighterLanguage]) {
        self.syntaxHighlighterConfiguration = SyntaxHighlighterConfiguration(languages: languages)
    }
}

/// Tests for `SyntaxHighlightGenerator` dependency resolution and runtime output.
@Suite("SyntaxHighlightGenerator Tests")
struct SyntaxHighlightGeneratorTests {
    private static let allLanguages: [HighlighterLanguage] = [
        .appleScript, .bash, .c, .cLike, .cPlusPlus, .cSharp, .css, .dart,
        .git, .go, .html, .java, .javaScript, .json, .kotlin, .markdown,
        .markup, .markupTemplating, .objectiveC, .perl, .php, .python,
        .ruby, .rust, .sql, .swift, .typeScript, .webAssembly, .yaml
    ]

    private func generate(
        configuredLanguages: [HighlighterLanguage],
        discoveredLanguages: [HighlighterLanguage] = []
    ) throws -> (script: String, errors: [PublishingError]) {
        let site = HighlighterTestSite(languages: configuredLanguages)
        let context = try PublishingContext.initialize(for: site, from: #filePath)
        for language in discoveredLanguages {
            context.syntaxHighlighters.append(language)
        }
        let generator = SyntaxHighlightGenerator(site: site)
        let script = generator.generateSyntaxHighlighters(context: context)
        return (script, context.errors)
    }

    private func assertDependencyOrder(_ filenames: [String]) {
        #expect(filenames.first == "Resources/js/prism-core")
        #expect(Set(filenames).count == filenames.count)
    }

    private func assertPrecedes(_ first: String, _ second: String, in filenames: [String]) {
        guard let firstIndex = filenames.firstIndex(of: first),
              let secondIndex = filenames.firstIndex(of: second) else {
            Issue.record("Expected both \(first) and \(second) in \(filenames)")
            return
        }
        #expect(firstIndex < secondIndex)
    }

    @Test("Issue 836 configuration resolves transitive dependencies in topological order")
    func issue836DependencyOrder() {
        let site = HighlighterTestSite(languages: [
            .swift, .c, .cSharp, .python, .javaScript, .typeScript
        ])
        let generator = SyntaxHighlightGenerator(site: site)
        let filenames = Array(generator.resolvedFilenames(from: OrderedSet(
            site.syntaxHighlighterConfiguration.languages
        )))

        assertDependencyOrder(filenames)
        assertPrecedes("Resources/js/prism-core", "Resources/js/prism-clike", in: filenames)
        assertPrecedes("Resources/js/prism-clike", "Resources/js/prism-c", in: filenames)
        assertPrecedes("Resources/js/prism-clike", "Resources/js/prism-csharp", in: filenames)
        assertPrecedes("Resources/js/prism-clike", "Resources/js/prism-javascript", in: filenames)
        assertPrecedes("Resources/js/prism-javascript", "Resources/js/prism-typescript", in: filenames)
    }

    @Test("Dependent language pairs resolve dependencies first regardless of input order", arguments: [
        [HighlighterLanguage.javaScript, .typeScript],
        [.typeScript, .javaScript],
        [.c, .cPlusPlus],
        [.cPlusPlus, .c],
        [.c, .objectiveC],
        [.objectiveC, .c],
        [.markup, .markdown],
        [.markdown, .markup],
        [.markup, .markupTemplating, .php],
        [.php],
        [.cLike, .javaScript, .typeScript]
    ])
    func dependentPairOrdering(languages: [HighlighterLanguage]) {
        let site = HighlighterTestSite(languages: languages)
        let generator = SyntaxHighlightGenerator(site: site)
        let filenames = Array(generator.resolvedFilenames(from: OrderedSet(languages)))

        assertDependencyOrder(filenames)
        for language in languages {
            var current: HighlighterLanguage? = language
            while let active = current, let dependency = active.dependency {
                assertPrecedes(
                    "Resources/js/\(dependency.resourceName)",
                    "Resources/js/\(active.resourceName)",
                    in: filenames
                )
                current = dependency
            }
        }
    }

    @Test("Every language individually places core and all transitive dependencies first")
    func individualLanguageOrdering() {
        let generator = SyntaxHighlightGenerator(site: HighlighterTestSite(languages: []))

        for language in Self.allLanguages {
            let filenames = Array(generator.resolvedFilenames(from: OrderedSet([language])))
            assertDependencyOrder(filenames)

            var current: HighlighterLanguage? = language
            while let active = current, let dependency = active.dependency {
                assertPrecedes(
                    "Resources/js/\(dependency.resourceName)",
                    "Resources/js/\(active.resourceName)",
                    in: filenames
                )
                current = dependency
            }
        }
    }

    @Test("Alias languages sharing prism-markup are deduplicated")
    func htmlAndMarkupDeduplicated() {
        let generator = SyntaxHighlightGenerator(site: HighlighterTestSite(languages: [.html, .markup]))
        let filenames = Array(generator.resolvedFilenames(from: OrderedSet([.html, .markup])))

        #expect(filenames == ["Resources/js/prism-core", "Resources/js/prism-markup"])
    }

    @Test("Generated output separates concatenated scripts with newlines")
    func generatedOutputUsesNewlineSeparator() throws {
        let (script, errors) = try generate(configuredLanguages: [.swift])
        #expect(errors.isEmpty)
        #expect(script.contains("\n\nPrism.languages.swift="))
    }

    #if canImport(JavaScriptCore)
    private func prismKey(for language: HighlighterLanguage) -> String {
        switch language {
        case .markupTemplating: "markup-templating"
        default: language.rawValue
        }
    }

    @Test("Issue 836 bundle executes cleanly in JavaScriptCore and registers grammars")
    func issue836ExecutesInJavaScriptCore() throws {
        let (script, errors) = try generate(
            configuredLanguages: [.swift, .c, .cSharp, .python, .javaScript, .typeScript]
        )
        #expect(errors.isEmpty)

        let context = try #require(JSContext())
        context.evaluateScript(script)
        #expect(context.exception == nil)

        for key in ["clike", "c", "csharp", "javascript", "typescript", "python", "swift"] {
            let defined = context.evaluateScript("typeof Prism.languages['\(key)'] === 'object'")
            #expect(defined?.toBool() == true, "Expected Prism.languages.\(key) to be defined")
        }
    }

    @Test("Site-configured and block-discovered languages execute cleanly together")
    func mixedConfiguredAndDiscoveredLanguagesExecuteInJavaScriptCore() throws {
        let (script, errors) = try generate(
            configuredLanguages: [.javaScript],
            discoveredLanguages: [.typeScript]
        )
        #expect(errors.isEmpty)

        let context = try #require(JSContext())
        context.evaluateScript(script)
        #expect(context.exception == nil)
        #expect(context.evaluateScript("typeof Prism.languages.typescript === 'object'")?.toBool() == true)
    }

    @Test("Every language individually executes cleanly in JavaScriptCore")
    func everyLanguageExecutesIndividuallyInJavaScriptCore() throws {
        for language in Self.allLanguages {
            let (script, errors) = try generate(configuredLanguages: [language])
            let context = try #require(JSContext())
            context.evaluateScript(script)
            #expect(context.exception == nil, "JS exception for \(language): \(String(describing: context.exception))")

            if language == .json {
                // Pre-existing: prism-json.js is not bundled in Sources/Ignite/Resources/js/.
                #expect(errors.count == 1)
                continue
            }

            #expect(errors.isEmpty, "Unexpected errors for \(language): \(errors)")
            let key = prismKey(for: language)
            let defined = context.evaluateScript("typeof Prism.languages['\(key)'] === 'object'")
            #expect(defined?.toBool() == true, "Expected Prism.languages.\(key) to be defined for \(language)")
        }
    }

    @Test("PHP bundle highlights PHP tags without runtime errors")
    func phpHighlightsInJavaScriptCore() throws {
        let (script, errors) = try generate(configuredLanguages: [.php])
        #expect(errors.isEmpty)

        let context = try #require(JSContext())
        context.evaluateScript(script)
        #expect(context.exception == nil)

        let highlighted = context.evaluateScript(
            "Prism.highlight('<?php echo 1; ?>', Prism.languages.php, 'php')"
        )
        #expect(context.exception == nil)
        #expect(highlighted?.toString().contains("token php") == true)
    }

    @Test("All languages combined execute cleanly in both forward and reversed order")
    func allLanguagesCombinedExecuteInJavaScriptCore() throws {
        for languages in [Self.allLanguages, Self.allLanguages.reversed()] {
            let (script, _) = try generate(configuredLanguages: languages)
            let context = try #require(JSContext())
            context.evaluateScript(script)
            #expect(context.exception == nil, "JS exception: \(String(describing: context.exception))")
        }
    }
    #endif
}
