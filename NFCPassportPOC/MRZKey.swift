import Foundation

nonisolated enum MRZKey {
    static func find(in text: String) -> String? {
        for line in text.components(separatedBy: .newlines) {
            let chars = Array(line.uppercased().filter { !$0.isWhitespace }.map { $0 == "«" ? "<" : $0 })
            guard chars.count >= 28, "MFX<".contains(chars[20]) else { continue }
            let number = String(chars[0..<10])
            let birth = String(chars[13..<20])
            let expiry = String(chars[21..<28])
            guard [number, birth, expiry].allSatisfy(isValid),
                  (birth + expiry).allSatisfy({ $0.isASCII && $0.isNumber })
            else { continue }
            return number + birth + expiry
        }
        return nil
    }

    static func checkDigit(_ field: String) -> String {
        let weights = [7, 3, 1]
        let sum = field.enumerated().reduce(0) { total, item in
            total + value(of: item.element) * weights[item.offset % 3]
        }
        return String(sum % 10)
    }

    private static func isValid(_ fieldWithCheckDigit: String) -> Bool {
        checkDigit(String(fieldWithCheckDigit.dropLast())) == String(fieldWithCheckDigit.last!)
    }

    private static func value(of character: Character) -> Int {
        if let digit = character.wholeNumberValue { return digit }
        if let ascii = character.asciiValue, character.isLetter { return Int(ascii) - 55 }
        return 0
    }
}
