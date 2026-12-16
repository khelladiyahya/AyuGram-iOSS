import Foundation

public enum AyuGramFuzzySearch {
    private struct Token {
        let raw: [Character]
        let latin: [Character]
    }

    private static let latinLayout = Array("qwertyuiop[]asdfghjkl;'zxcvbnm,.`")
    private static let cyrillicLayout = Array("йцукенгшщзхъфывапролджэячсмитьбюё")

    private static let latinToCyrillic: [Character: Character] = {
        var result: [Character: Character] = [:]
        for (index, character) in latinLayout.enumerated() where index < cyrillicLayout.count {
            result[character] = cyrillicLayout[index]
        }
        return result
    }()

    private static let cyrillicToLatin: [Character: Character] = {
        var result: [Character: Character] = [:]
        for (index, character) in cyrillicLayout.enumerated() where index < latinLayout.count {
            result[character] = latinLayout[index]
        }
        return result
    }()

    private static let transliteration: [Character: String] = [
        "а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ж": "zh", "з": "z", "и": "i", "к": "k",
        "л": "l", "м": "m", "н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u", "ф": "f",
        "х": "h", "ц": "c", "ч": "ch", "ш": "sh", "щ": "sch", "ъ": "", "ы": "y", "ь": "", "э": "e", "ю": "yu",
        "я": "ya", "і": "i", "ї": "i", "є": "e", "ґ": "g"
    ]

    private static var tokenCache: [String: [Token]] = [:]
    private static let tokenCacheLock = NSLock()

    public static func normalize(_ string: String) -> String {
        let folded = string.lowercased().folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
        var result = ""
        result.reserveCapacity(folded.count)
        var lastWasSpace = true
        for character in folded {
            let mapped: Character
            switch character {
            case "ё":
                mapped = "е"
            case "й":
                mapped = "и"
            default:
                mapped = character
            }
            if mapped.isLetter || mapped.isNumber {
                result.append(mapped)
                lastWasSpace = false
            } else if !lastWasSpace {
                result.append(" ")
                lastWasSpace = true
            }
        }
        if result.hasSuffix(" ") {
            result.removeLast()
        }
        return result
    }

    private static func latinForm(_ characters: [Character]) -> [Character] {
        var result: [Character] = []
        result.reserveCapacity(characters.count)
        for character in characters {
            if let mapped = transliteration[character] {
                result.append(contentsOf: mapped)
            } else {
                result.append(character)
            }
        }
        return result
    }

    private static func tokens(_ string: String) -> [Token] {
        tokenCacheLock.lock()
        let cached = tokenCache[string]
        tokenCacheLock.unlock()
        if let cached {
            return cached
        }
        let normalized = normalize(string)
        let result = normalized.split(separator: " ").map { part -> Token in
            let raw = Array(part)
            return Token(raw: raw, latin: latinForm(raw))
        }
        tokenCacheLock.lock()
        if tokenCache.count > 4000 {
            tokenCache.removeAll()
        }
        tokenCache[string] = result
        tokenCacheLock.unlock()
        return result
    }

    private static func editDistance(_ a: ArraySlice<Character>, _ b: ArraySlice<Character>, limit: Int) -> Int {
        let a = Array(a)
        let b = Array(b)
        if a.isEmpty {
            return b.count
        }
        if b.isEmpty {
            return a.count
        }
        if abs(a.count - b.count) > limit {
            return limit + 1
        }
        var previousPrevious = [Int](repeating: 0, count: b.count + 1)
        var previous = Array(0 ... b.count)
        var current = [Int](repeating: 0, count: b.count + 1)
        for i in 1 ... a.count {
            current[0] = i
            var rowMinimum = current[0]
            for j in 1 ... b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                var value = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
                if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                    value = min(value, previousPrevious[j - 2] + 1)
                }
                current[j] = value
                rowMinimum = min(rowMinimum, value)
            }
            if rowMinimum > limit {
                return limit + 1
            }
            previousPrevious = previous
            previous = current
        }
        return previous[b.count]
    }

    private static func allowedTypos(_ length: Int) -> Int {
        if length <= 2 {
            return 0
        } else if length <= 4 {
            return 1
        } else if length <= 8 {
            return 2
        } else {
            return 3
        }
    }

    private static func trigrams(_ characters: [Character]) -> Set<String> {
        let padded: [Character] = [" "] + characters + [" "]
        var result = Set<String>()
        if padded.count < 3 {
            return result
        }
        for index in 0 ..< (padded.count - 2) {
            result.insert(String(padded[index ..< index + 3]))
        }
        return result
    }

    private static func characterScore(_ query: [Character], _ token: [Character]) -> Double {
        if query.isEmpty || token.isEmpty {
            return 0.0
        }
        if query == token {
            return 1.0
        }
        if token.starts(with: query) {
            return 0.88 + 0.1 * Double(query.count) / Double(token.count)
        }
        if query.count >= 4 && query.starts(with: token) && token.count >= 4 {
            return 0.8
        }
        if query.count >= 3 {
            let tokenString = String(token)
            let queryString = String(query)
            if tokenString.contains(queryString) {
                return 0.72
            }
        }
        let allowed = allowedTypos(query.count)
        if allowed > 0 {
            var best = allowed + 1
            let lower = max(1, query.count - allowed)
            let upper = min(token.count, query.count + allowed)
            if lower <= upper {
                for length in lower ... upper {
                    let distance = editDistance(token[0 ..< length], query[0 ..< query.count], limit: allowed)
                    best = min(best, distance)
                    if best == 0 {
                        break
                    }
                }
            }
            if best <= allowed {
                let penalty = Double(best) / Double(max(query.count, 1))
                return max(0.45, 0.78 - penalty * 0.9)
            }
        }
        if query.count >= 4 && token.count >= 3 {
            let a = trigrams(query)
            let b = trigrams(token)
            let union = a.union(b).count
            if union > 0 {
                let similarity = Double(a.intersection(b).count) / Double(union)
                if similarity >= 0.42 {
                    return 0.35 + similarity * 0.3
                }
            }
        }
        return 0.0
    }

    private static func tokenScore(_ query: Token, _ token: Token) -> Double {
        var best = characterScore(query.raw, token.raw)
        if best < 1.0 && (query.latin != query.raw || token.latin != token.raw) {
            best = max(best, characterScore(query.latin, token.latin) * 0.93)
        }
        return best
    }

    private static func layoutVariants(_ query: String) -> [String] {
        let lowered = query.lowercased()
        var toCyrillic = ""
        var toLatin = ""
        var hasLatin = false
        var hasCyrillic = false
        for character in lowered {
            if let mapped = latinToCyrillic[character] {
                toCyrillic.append(mapped)
                hasLatin = true
            } else {
                toCyrillic.append(character)
            }
            if let mapped = cyrillicToLatin[character] {
                toLatin.append(mapped)
                hasCyrillic = true
            } else {
                toLatin.append(character)
            }
        }
        var result: [String] = []
        if hasLatin {
            result.append(toCyrillic)
        }
        if hasCyrillic {
            result.append(toLatin)
        }
        return result
    }

    private static func score(queryTokens: [Token], compactQuery: String, title: String, keywords: [String], breadcrumbs: [String]) -> Double {
        if queryTokens.isEmpty {
            return 0.0
        }
        let titleTokens = tokens(title)
        let keywordTokens = keywords.flatMap { tokens($0) }
        let breadcrumbTokens = breadcrumbs.flatMap { tokens($0) }
        var total = 0.0
        var titleHits = 0
        for queryToken in queryTokens {
            var best = 0.0
            for token in titleTokens {
                best = max(best, tokenScore(queryToken, token))
                if best >= 1.0 {
                    break
                }
            }
            if best > 0.0 {
                titleHits += 1
            }
            if best < 0.95 {
                for token in keywordTokens {
                    best = max(best, tokenScore(queryToken, token) * 0.86)
                    if best >= 0.86 {
                        break
                    }
                }
            }
            if best < 0.6 {
                for token in breadcrumbTokens {
                    best = max(best, tokenScore(queryToken, token) * 0.62)
                }
            }
            if best <= 0.0 {
                return 0.0
            }
            total += best
        }
        var result = total / Double(queryTokens.count)
        let normalizedTitle = normalize(title)
        let compactTitle = normalizedTitle.replacingOccurrences(of: " ", with: "")
        if !compactQuery.isEmpty {
            if compactTitle.hasPrefix(compactQuery) {
                result += 0.25
            } else if compactQuery.count >= 3 && compactTitle.contains(compactQuery) {
                result += 0.12
            }
        }
        if titleHits == queryTokens.count {
            result += 0.08
        }
        return result
    }

    public static func score(query: String, title: String, keywords: [String] = [], breadcrumbs: [String] = []) -> Double {
        let queryTokens = tokens(query)
        let compactQuery = normalize(query).replacingOccurrences(of: " ", with: "")
        var best = score(queryTokens: queryTokens, compactQuery: compactQuery, title: title, keywords: keywords, breadcrumbs: breadcrumbs)
        if best < 0.95 {
            for variant in layoutVariants(query) {
                let variantTokens = tokens(variant)
                let variantCompact = normalize(variant).replacingOccurrences(of: " ", with: "")
                best = max(best, score(queryTokens: variantTokens, compactQuery: variantCompact, title: title, keywords: keywords, breadcrumbs: breadcrumbs) * 0.95)
            }
        }
        return best >= 0.42 ? best : 0.0
    }

    public static func rank<T>(_ items: [T], query: String, fields: (T) -> (title: String, keywords: [String], breadcrumbs: [String])) -> [T] {
        var scored: [(Int, Double)] = []
        for (index, item) in items.enumerated() {
            let value = fields(item)
            let itemScore = score(query: query, title: value.title, keywords: value.keywords, breadcrumbs: value.breadcrumbs)
            if itemScore > 0.0 {
                scored.append((index, itemScore))
            }
        }
        scored.sort { lhs, rhs in
            if lhs.1 != rhs.1 {
                return lhs.1 > rhs.1
            }
            return lhs.0 < rhs.0
        }
        return scored.map { items[$0.0] }
    }
}
