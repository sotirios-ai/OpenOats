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

    static func selection(_ question: String, titles: [String]) -> Int? {
        let words = question.lowercased().split { !$0.isLetter && !$0.isNumber }
        let filler = Set("tell telle me about the hte teh that one meeting call please recap summarize".split(separator:" "))
        let identifiers = Set(words).subtracting(filler)
        guard !identifiers.isEmpty else { return nil }
        let matches = titles.indices.filter { index in
            let title = titles[index].lowercased().split { !$0.isLetter && !$0.isNumber }
            return identifiers.isSubset(of:Set(title))
        }
        return matches.count == 1 ? matches.first : nil
    }

    static func stepsBack(_ text: String) -> Int? {
        let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }
            .filter { !["the","hte","teh","please","what","about","and"].contains($0) }
            .joined(separator:" ")
        if ["previous","previous one","previous oene","previous meeting","one before","one before that","before that","previous to that","previosu to tha","previous to tha","previous to this"].contains(words) { return 1 }
        let parts = words.split(separator:" ")
        if parts.count == 3, ["meeting","meetings","calls"].contains(parts[1]), parts[2] == "back",
           let count = Int(parts[0]), count > 0 { return count }
        return nil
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
