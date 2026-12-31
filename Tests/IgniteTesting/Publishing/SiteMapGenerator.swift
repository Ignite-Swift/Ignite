//
// SiteMapGenerator.swift
// Ignite
// https://www.github.com/twostraws/Ignite
// See LICENSE for license information.
//

import Foundation
import Testing

@testable import Ignite

/// Tests for the `SiteMapGenerator` output formatting.
@Suite("SiteMapGenerator Tests")
struct SiteMapGeneratorTests {
    /// Creates a fresh PublishingContext to avoid shared singleton state leaking between tests.
    private func freshContext() throws -> PublishingContext {
        try PublishingContext.initialize(for: TestSite(), from: #filePath)
    }

    @Test("Empty sitemap produces valid XML wrapper", .publishingContext())
    func emptySitemap() throws {
        let context = try freshContext()
        let generator = SiteMapGenerator(context: context)
        let output = generator.generateSiteMap()

        #expect(output == """
        <?xml version="1.0" encoding="UTF-8"?>\
        <urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\
        </urlset>
        """)
    }

    @Test("Single location produces correct XML entry", .publishingContext())
    func singleLocation() throws {
        let context = try freshContext()
        context.addToSiteMap("/about", priority: 0.8)
        let generator = SiteMapGenerator(context: context)
        let output = generator.generateSiteMap()

        #expect(output.contains("<url><loc>https://www.example.com/about/</loc><priority>0.8</priority></url>"))
    }

    @Test("Multiple locations produce correct XML entries", .publishingContext())
    func multipleLocations() throws {
        let context = try freshContext()
        context.addToSiteMap("/", priority: 1.0)
        context.addToSiteMap("/about", priority: 0.8)
        context.addToSiteMap("/blog", priority: 0.6)
        let generator = SiteMapGenerator(context: context)
        let output = generator.generateSiteMap()

        #expect(output.contains("<priority>1.0</priority>"))
        #expect(output.contains("<priority>0.8</priority>"))
        #expect(output.contains("<priority>0.6</priority>"))
        #expect(output.contains("<loc>https://www.example.com/</loc>"))
        #expect(output.contains("<loc>https://www.example.com/about/</loc>"))
        #expect(output.contains("<loc>https://www.example.com/blog/</loc>"))
    }

    @Test("Sitemap uses site URL for location prefix", .publishingContext())
    func siteURLPrefix() throws {
        let context = try freshContext()
        context.addToSiteMap("/page", priority: 0.5)
        let generator = SiteMapGenerator(context: context)
        let output = generator.generateSiteMap()

        #expect(output.contains("<loc>https://www.example.com/page/</loc>"))
    }

    @Test("Sitemap preserves insertion order", .publishingContext())
    func preservesOrder() throws {
        let context = try freshContext()
        context.addToSiteMap("/second", priority: 0.5)
        context.addToSiteMap("/first", priority: 0.9)
        let generator = SiteMapGenerator(context: context)
        let output = generator.generateSiteMap()

        let secondRange = try #require(output.range(of: "/second"))
        let firstRange = try #require(output.range(of: "/first"))

        #expect(secondRange.lowerBound < firstRange.lowerBound)
    }

    private func parsedLocations(from xml: String) throws -> [String] {
        let document = try XMLDocument(xmlString: xml)
        let xpath = "/*[local-name()='urlset']/*[local-name()='url']/*[local-name()='loc']"
        return try document.nodes(forXPath: xpath).compactMap(\.stringValue)
    }

    @Test("Path containing ampersand produces valid escaped XML", .publishingContext())
    func escapesAmpersandInPath() throws {
        let context = try freshContext()
        context.addToSiteMap("/photos/Black & white", priority: 0.7)
        let generator = SiteMapGenerator(context: context)
        let output = generator.generateSiteMap()

        #expect(output.contains("<loc>https://www.example.com/photos/Black &amp; white/</loc>"))
        #expect(try parsedLocations(from: output) == ["https://www.example.com/photos/Black & white/"])
    }

    @Test("Path containing all XML metacharacters produces valid escaped XML", .publishingContext())
    func escapesAllXMLMetacharactersInPath() throws {
        let context = try freshContext()
        let path = #"/a & b/<c>/"d"/'e'"#
        context.addToSiteMap(path, priority: 0.5)
        let generator = SiteMapGenerator(context: context)
        let output = generator.generateSiteMap()

        #expect(output.contains(
            "<loc>https://www.example.com/a &amp; b/&lt;c&gt;/&quot;d&quot;/&apos;e&apos;/</loc>"
        ))
        #expect(try parsedLocations(from: output) == ["https://www.example.com\(path)/"])
    }

    @Test("Path containing literal entity reference is escaped to round-trip", .publishingContext())
    func escapesLiteralEntityReferenceInPath() throws {
        let context = try freshContext()
        context.addToSiteMap("/terms/&amp;/info", priority: 0.5)
        let generator = SiteMapGenerator(context: context)
        let output = generator.generateSiteMap()

        #expect(output.contains("<loc>https://www.example.com/terms/&amp;amp;/info/</loc>"))
        #expect(try parsedLocations(from: output) == ["https://www.example.com/terms/&amp;/info/"])
    }

    @Test("Normal paths remain unchanged and parse as valid XML", .publishingContext())
    func normalPathsRemainUnchangedAndValid() throws {
        let context = try freshContext()
        context.addToSiteMap("/", priority: 1.0)
        context.addToSiteMap("/about", priority: 0.8)
        context.addToSiteMap("/photos/black%20and%20white/", priority: 0.6)
        let generator = SiteMapGenerator(context: context)
        let output = generator.generateSiteMap()

        let expected = """
        <?xml version="1.0" encoding="UTF-8"?>\
        <urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\
        <url><loc>https://www.example.com/</loc><priority>1.0</priority></url>\
        <url><loc>https://www.example.com/about/</loc><priority>0.8</priority></url>\
        <url><loc>https://www.example.com/photos/black%20and%20white/</loc><priority>0.6</priority></url>\
        </urlset>
        """
        #expect(output == expected)
        #expect(try parsedLocations(from: output) == [
            "https://www.example.com/",
            "https://www.example.com/about/",
            "https://www.example.com/photos/black%20and%20white/"
        ])
    }
}
