import Foundation

struct AlgebraAnswerSeed: Hashable, Sendable {
    let questionKey: String
    let answerText: String
    let sortIndex: Int
    let unitTitle: String
    let isMockExam: Bool
}

enum AlgebraCatalogError: LocalizedError {
    case invalidRow(String)
    case duplicateKey(String)
    case missingKeys([String])
    case unexpectedCount(expected: Int, actual: Int)

    var errorDescription: String? {
        switch self {
        case .invalidRow(let row):
            "내장 정답 행을 읽을 수 없습니다: \(row)"
        case .duplicateKey(let key):
            "내장 정답에 중복 문제 번호가 있습니다: \(key)"
        case .missingKeys(let keys):
            "내장 정답에서 문제 번호가 누락되었습니다: \(keys.joined(separator: ", "))"
        case .unexpectedCount(let expected, let actual):
            "내장 정답 개수가 올바르지 않습니다. 예상 \(expected)개, 실제 \(actual)개"
        }
    }
}

/// 사용자가 제공한 `자이스토리 대수 답지.pdf`의 빠른 정답 341~344쪽을
/// 2026-08-12에 확대 이미지로 직접 대조해 만든 검증 예시 카탈로그다.
///
/// 이 프리뷰는 본문 각 단원 1~10번과 단원별 모의고사 전 문항만 포함한다.
/// 답지 PDF와 답지 페이지 이미지는 앱 번들에 포함하지 않는다.
enum BuiltInAlgebraAnswerCatalog {
    static let id = "xistory-algebra-pages-341-344-preview-1"
    static let title = "Xistory 고2 대수"
    static let edition = "제공된 빠른 정답 341~344쪽 기준"
    static let expectedEntryCount = 204
    static let coverageSummary = "본문 A~J 각 1~10번 + 단원별 모의고사 전 문항"

    static func validatedEntries() throws -> [AlgebraAnswerSeed] {
        var seen = Set<String>()
        var entries: [AlgebraAnswerSeed] = []

        for rawLine in rawData.split(whereSeparator: \.isNewline) {
            let line = String(rawLine).trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }

            let fields = line.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            guard fields.count == 2 else { throw AlgebraCatalogError.invalidRow(line) }

            let key = String(fields[0]).trimmingCharacters(in: .whitespaces)
            let answer = String(fields[1]).trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, !answer.isEmpty else { throw AlgebraCatalogError.invalidRow(line) }
            guard seen.insert(key).inserted else { throw AlgebraCatalogError.duplicateKey(key) }

            entries.append(
                AlgebraAnswerSeed(
                    questionKey: key,
                    answerText: answer,
                    sortIndex: sortIndex(for: key),
                    unitTitle: unitTitle(for: key),
                    isMockExam: key.hasPrefix("M-")
                )
            )
        }

        guard entries.count == expectedEntryCount else {
            throw AlgebraCatalogError.unexpectedCount(expected: expectedEntryCount, actual: entries.count)
        }

        let missing = expectedKeys.subtracting(seen).sorted()
        guard missing.isEmpty else { throw AlgebraCatalogError.missingKeys(missing) }
        return entries.sorted { $0.sortIndex < $1.sortIndex }
    }

    private static var expectedKeys: Set<String> {
        var keys = Set<String>()
        for unit in unitOrder {
            for number in 1...10 {
                keys.insert("\(unit)-\(String(format: "%02d", number))")
            }
        }

        let mockCounts: [String: Int] = [
            "A": 10, "B": 10, "C": 10, "D": 11, "E": 11,
            "F": 11, "G": 10, "H": 13, "I": 10, "J": 8
        ]
        for unit in unitOrder {
            guard let count = mockCounts[unit] else { continue }
            for number in 1...count {
                keys.insert("M-\(unit)-\(String(format: "%02d", number))")
            }
        }
        return keys
    }

    private static let unitOrder = ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J"]

    private static let unitTitles: [String: String] = [
        "A": "지수",
        "B": "로그",
        "C": "지수함수와 로그함수",
        "D": "지수함수와 로그함수의 활용",
        "E": "삼각함수",
        "F": "삼각함수의 그래프",
        "G": "삼각함수의 활용",
        "H": "등차수열과 등비수열",
        "I": "수열의 합",
        "J": "수학적 귀납법"
    ]

    private static func unitTitle(for key: String) -> String {
        let parts = key.split(separator: "-")
        let unit = key.hasPrefix("M-") ? String(parts[safe: 1] ?? "") : String(parts[safe: 0] ?? "")
        let base = unitTitles[unit] ?? "대수"
        return key.hasPrefix("M-") ? "\(base) - 단원별 모의고사" : base
    }

    private static func sortIndex(for key: String) -> Int {
        let parts = key.split(separator: "-")
        let isMock = key.hasPrefix("M-")
        let unit = isMock ? String(parts[safe: 1] ?? "") : String(parts[safe: 0] ?? "")
        let numberText = isMock ? String(parts[safe: 2] ?? "0") : String(parts[safe: 1] ?? "0")
        let unitIndex = unitOrder.firstIndex(of: unit) ?? unitOrder.count
        return (isMock ? 100_000 : 0) + unitIndex * 1_000 + (Int(numberText) ?? 0)
    }

    private static let rawData = #"""
    # 본문: 각 단원 1~10번
    A-01|-1, (1±√3i)/2
    A-02|±2i, ±2
    A-03|-2
    A-04|-3, 3
    A-05|2
    A-06|-2
    A-07|-5
    A-08|4
    A-09|5
    A-10|3
    B-01|3=log₃27
    B-02|-3=log₂0.125
    B-03|1/2=log₄₉7
    B-04|0=log₅1
    B-05|5²=25
    B-06|3^(1/2)=√3
    B-07|4³=64
    B-08|(1/2)⁴=1/16
    B-09|x>4
    B-10|1<x<2 또는 x>2
    C-01|ㄱ, ㄹ, ㅂ
    C-02|4
    C-03|1/2
    C-04|4√2
    C-05|1
    C-06|1/9
    C-07|27
    C-08|√3/3
    C-09|9
    C-10|ㄹ, ㅁ
    D-01|x=2
    D-02|x=-1/4
    D-03|x=-2
    D-04|x=3
    D-05|x=5/2
    D-06|x=2
    D-07|(가) t, (나) 4, (다) 2
    D-08|x=1 또는 x=3
    D-09|x=-2
    D-10|x=0
    E-01|그림 참조: 120°
    E-02|그림 참조: 420°
    E-03|그림 참조: -30°
    E-04|그림 참조: -465°
    E-05|360°×n+55°
    E-06|360°×n+250°
    E-07|360°×n+50°
    E-08|360°×n+45°
    E-09|360°×n+30°
    E-10|360°×n+150°
    F-01|11
    F-02|2
    F-03|2
    F-04|35/9
    F-05|ㄴ, ㄷ
    F-06|ㄴ, ㄹ
    F-07|ㄴ, ㄷ
    F-08|sin(π/12)<sin(π/11)<sin(π/10)
    F-09|cos(7π/8)<cos(6π/7)<cos(4π/5)
    F-10|tan(-π/5)<tan(π/8)<tan(π/7)
    G-01|√5/5
    G-02|8
    G-03|60°
    G-04|6√6
    G-05|3√3
    G-06|2
    G-07|a=b인 이등변삼각형
    G-08|∠A=90°인 직각삼각형
    G-09|2√5
    G-10|2
    H-01|1, 5, 9, 13, 17
    H-02|1, 4, 9, 16, 25
    H-03|0
    H-04|90
    H-05|aₙ=2n-1
    H-06|aₙ=-6n+59
    H-07|aₙ=3n+5
    H-08|aₙ=2n+2
    H-09|aₙ=-3n+32
    H-10|x=1, y=-2
    I-01|2+4+6+⋯+12
    I-02|3+6+11+18+27
    I-03|4+7+10+⋯+31
    I-04|Σ(k=1…100) k
    I-05|Σ(k=1…50) k²
    I-06|Σ(k=1…100) k(k+1)
    I-07|10
    I-08|-30
    I-09|550
    I-10|35
    J-01|8
    J-02|65
    J-03|15
    J-04|aₙ=5n-4
    J-05|aₙ=2×3^(n-1)
    J-06|aₙ=(n²-n+2)/2 (n≥1)
    J-07|aₙ=2/n (n≥1)
    J-08|39
    J-09|100
    J-10|(가) n=1, (나) 2k+1

    # 내신+수능 대비 단원별 모의고사: 전 문항
    M-A-01|2
    M-A-02|④
    M-A-03|②
    M-A-04|16
    M-A-05|30
    M-A-06|④
    M-A-07|②
    M-A-08|25
    M-A-09|③
    M-A-10|19
    M-B-01|128
    M-B-02|①
    M-B-03|③
    M-B-04|②
    M-B-05|32
    M-B-06|12
    M-B-07|②
    M-B-08|③
    M-B-09|14
    M-B-10|11
    M-C-01|27
    M-C-02|③
    M-C-03|64
    M-C-04|⑤
    M-C-05|④
    M-C-06|70
    M-C-07|15
    M-C-08|⑤
    M-C-09|⑤
    M-C-10|22
    M-D-01|①
    M-D-02|④
    M-D-03|10
    M-D-04|26
    M-D-05|③
    M-D-06|6
    M-D-07|32
    M-D-08|⑤
    M-D-09|25
    M-D-10|③
    M-D-11|6
    M-E-01|④
    M-E-02|3
    M-E-03|④
    M-E-04|150
    M-E-05|12
    M-E-06|③
    M-E-07|⑤
    M-E-08|⑤
    M-E-09|③
    M-E-10|①
    M-E-11|1
    M-F-01|9
    M-F-02|①
    M-F-03|③
    M-F-04|①
    M-F-05|6
    M-F-06|8
    M-F-07|④
    M-F-08|①
    M-F-09|①
    M-F-10|④
    M-F-11|18
    M-G-01|③
    M-G-02|④
    M-G-03|②
    M-G-04|①
    M-G-05|③
    M-G-06|③
    M-G-07|③
    M-G-08|③
    M-G-09|④
    M-G-10|51
    M-H-01|12
    M-H-02|183
    M-H-03|64
    M-H-04|①
    M-H-05|①
    M-H-06|④
    M-H-07|⑤
    M-H-08|②
    M-H-09|15
    M-H-10|③
    M-H-11|③
    M-H-12|72
    M-H-13|218
    M-I-01|③
    M-I-02|④
    M-I-03|⑤
    M-I-04|②
    M-I-05|88
    M-I-06|511
    M-I-07|④
    M-I-08|94
    M-I-09|③
    M-I-10|61
    M-J-01|⑤
    M-J-02|④
    M-J-03|④
    M-J-04|③
    M-J-05|①
    M-J-06|496
    M-J-07|⑤
    M-J-08|34
    """#
}

private extension Collection {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
