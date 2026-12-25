//
//  XMLTVParserDelegate.swift
//  DispatcherPVR
//
//  XMLTV parser
//

import Foundation

nonisolated final class XMLTVParserDelegate: NSObject, XMLParserDelegate {
    var programs: [Int: [Program]] = [:]
    private let channelNumberToId: [String: Int]

    private var currentElement: Field = .none
    private var currentChannelAttr = ""
    private var currentStartAttr = ""
    private var currentStopAttr = ""
    // Use buffer arrays + joined() to avoid O(n²) String += chunks for long descs.
    private var titleBuf: [String] = []
    private var subTitleBuf: [String] = []
    private var descBuf: [String] = []
    private var categoryBuf: [String] = []
    private var episodeNumBuf: [String] = []
    private var currentEpisodeNumSystem = ""
    private var parsedSeason: Int?
    private var parsedEpisode: Int?
    private var isNew = false
    private var isLive = false
    private var inProgramme = false

    private enum Field { case none, title, subTitle, desc, category, episodeNum, other }

    init(channelNumberToId: [String: Int]) {
        self.channelNumberToId = channelNumberToId
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "title": currentElement = .title
        case "sub-title": currentElement = .subTitle
        case "desc": currentElement = .desc
        case "category": currentElement = .category
        case "episode-num":
            currentElement = .episodeNum
            currentEpisodeNumSystem = attributeDict["system"] ?? ""
            episodeNumBuf.removeAll(keepingCapacity: true)
        case "new", "live":
            currentElement = .other
            if elementName == "new" { isNew = true } else { isLive = true }
        case "programme":
            isNew = false
            isLive = false
            currentElement = .other
            inProgramme = true
            currentChannelAttr = attributeDict["channel"] ?? ""
            currentStartAttr = attributeDict["start"] ?? ""
            currentStopAttr = attributeDict["stop"] ?? ""
            titleBuf.removeAll(keepingCapacity: true)
            subTitleBuf.removeAll(keepingCapacity: true)
            descBuf.removeAll(keepingCapacity: true)
            categoryBuf.removeAll(keepingCapacity: true)
            parsedSeason = nil
            parsedEpisode = nil
        default:
            currentElement = .other
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard inProgramme else { return }
        switch currentElement {
        case .title: titleBuf.append(string)
        case .subTitle: subTitleBuf.append(string)
        case .desc: descBuf.append(string)
        case .category: categoryBuf.append(string)
        case .episodeNum: episodeNumBuf.append(string)
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "episode-num" && inProgramme {
            let num = episodeNumBuf.joined().trimmingCharacters(in: .whitespacesAndNewlines)
            if currentEpisodeNumSystem == "xmltv_ns" {
                let parts = num.split(separator: ".")
                if parts.count >= 2,
                   let s = Int(parts[0]), let e = Int(parts[1]) {
                    parsedSeason = s + 1
                    parsedEpisode = e + 1
                }
            } else if currentEpisodeNumSystem == "onscreen" {
                if let info = SeriesInfo.parse(name: num) {
                    parsedSeason = info.season
                    parsedEpisode = info.episode
                }
            }
            currentElement = .other
            return
        }

        if elementName == "programme" {
            inProgramme = false

            guard let channelId = channelNumberToId[currentChannelAttr],
                  let startEpoch = EPGDate.xmltv(currentStartAttr),
                  let stopEpoch = EPGDate.xmltv(currentStopAttr),
                  stopEpoch > startEpoch else {
                return
            }

            // Hash directly without intermediate string allocation.
            var hasher = Hasher()
            hasher.combine(currentChannelAttr)
            hasher.combine(currentStartAttr)
            let programId = abs(hasher.finalize())

            let category = categoryBuf.joined()
            let genres: [String]? = category.isEmpty ? nil : [category]
            let title = titleBuf.joined()
            let subTitle = subTitleBuf.joined()
            let desc = descBuf.joined()

            let program = Program(
                id: programId,
                name: title,
                subtitle: subTitle.isEmpty ? nil : subTitle,
                desc: desc.isEmpty ? nil : desc,
                start: startEpoch,
                end: stopEpoch,
                genres: genres,
                channelId: channelId,
                season: parsedSeason,
                episode: parsedEpisode,
                flaggedNew: isNew,
                flaggedLive: isLive
            )

            programs[channelId, default: []].append(program)
        }

        if elementName != "programme" && elementName != "episode-num" {
            currentElement = .other
        }
    }
}
