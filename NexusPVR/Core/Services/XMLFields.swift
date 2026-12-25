//
//  XMLFields.swift
//  PVR Client
//
//  The small XML documents NextPVR answers its stream methods with, whatever the
//  format asked for
//

import Foundation

/// The text and the attributes of the elements, by name.
///
/// ```xml
/// <rsp stat="ok">
///   <percentage>100</percentage>
/// </rsp>
/// ```
nonisolated final class XMLFields: NSObject, XMLParserDelegate {
    private(set) var texts: [String: String] = [:]
    private(set) var attributes: [String: [String: String]] = [:]
    private var currentText = ""

    /// Nil when the document is not well-formed.
    init?(_ data: Data) {
        super.init()
        let parser = XMLParser(data: data)
        parser.delegate = self
        guard parser.parse() else { return nil }
    }

    func isTrue(_ name: String) -> Bool {
        (texts[name] as NSString?)?.boolValue ?? false
    }

    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String]
    ) {
        self.attributes[name] = attributes
        currentText = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        texts[name] = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        currentText = ""
    }
}
