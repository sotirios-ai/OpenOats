import Foundation

enum RecentMeetingQuery {
    enum Intent { case identity, summary }
    static func intent(_ text:String) -> Intent? {
        let words = text.lowercased().split { !$0.isLetter }.map(String.init)
        let filler = Set("hey hi dude please tell me what which when was is s our my the teh we i had have did do you can could name of most on at time date".split(separator:" ").map(String.init))
        let terms = words.filter { !filler.contains($0) }
        let summaryWords:Set<String> = ["about","aobut","abotu","abt","summary","summarize","summarise","recap","overview","topic","topics","discuss","discussed","cover","covered","talk","talked","happened"]
        let subject = terms.filter { !summaryWords.contains($0) && !["in","during","give","a","for","at"].contains($0) }
        guard subject.count == 2, ["last","latest","recent","previous","newest"].contains(subject[0]),
              ["meeting","call","sync"].contains(subject[1]) else { return nil }
        return terms.contains(where:summaryWords.contains) ? .summary : .identity
    }

    static func savedSummary(_ lines:[String]) -> String? {
        var depth: Int?, body: [String] = []
        for line in lines {
            let level = line.prefix { $0 == "#" }.count
            if level > 0 {
                if let depth, level <= depth { break }
                let heading = line.dropFirst(level).trimmingCharacters(in:.whitespaces).lowercased()
                if ["summary","meeting summary","overview","tldr","tl;dr"].contains(heading) { depth = level; continue }
            }
            if depth != nil { body.append(line) }
        }
        let result = body.joined(separator:"\n").trimmingCharacters(in:.whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }
}
