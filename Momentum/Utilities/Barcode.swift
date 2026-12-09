import Foundation

/// Retail barcodes: EAN-8, UPC-E (8 digits), UPC-A (12), EAN-13 (13), GTIN-14 (14).
enum Barcode {
    /// Digits only, or nil if the text can't be a retail barcode (wrong length or bad check digit).
    static func normalize(_ raw: String) -> String? {
        let code = raw.filter { !$0.isWhitespace }
        guard !code.isEmpty, code.allSatisfy({ $0.isASCII && $0.isNumber }),
              [8, 12, 13, 14].contains(code.count) else { return nil }
        // UPC-E's check digit belongs to its expanded UPC-A form, so 8-digit codes aren't checked.
        if code.count >= 12, !hasValidCheckDigit(code) { return nil }
        return code
    }

    /// GS1 mod-10: from the right (excluding the check digit), weights alternate 3, 1, 3, …
    static func hasValidCheckDigit(_ code: String) -> Bool {
        let digits = code.compactMap(\.wholeNumberValue)
        guard digits.count == code.count, digits.count >= 2, let check = digits.last else { return false }
        let sum = digits.dropLast().reversed().enumerated().reduce(0) { total, item in
            total + item.element * (item.offset.isMultiple(of: 2) ? 3 : 1)
        }
        return (10 - sum % 10) % 10 == check
    }

    /// iOS reports UPC-A as a 13-digit EAN with a leading 0, while databases may store either form.
    static func lookupCandidates(_ code: String) -> [String] {
        switch code.count {
        case 13 where code.hasPrefix("0"): [code, String(code.dropFirst())]
        case 12: [code, "0" + code]
        default: [code]
        }
    }

    /// Same product regardless of leading zeros (USDA pads some UPCs to 14 digits).
    static func matches(_ a: String, _ b: String) -> Bool {
        let strip = { (s: String) in String(s.drop { $0 == "0" }) }
        return !a.isEmpty && strip(a) == strip(b)
    }
}
