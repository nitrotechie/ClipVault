import AppKit

extension NSColor {
    /// Creates an sRGB color from "#RRGGBB" or "#RRGGBBAA".
    convenience init?(hexString: String) {
        var value = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6 || value.count == 8,
              let number = UInt64(value, radix: 16) else { return nil }

        let red: CGFloat
        let green: CGFloat
        let blue: CGFloat
        let alpha: CGFloat

        if value.count == 8 {
            red = CGFloat((number >> 24) & 0xFF) / 255
            green = CGFloat((number >> 16) & 0xFF) / 255
            blue = CGFloat((number >> 8) & 0xFF) / 255
            alpha = CGFloat(number & 0xFF) / 255
        } else {
            red = CGFloat((number >> 16) & 0xFF) / 255
            green = CGFloat((number >> 8) & 0xFF) / 255
            blue = CGFloat(number & 0xFF) / 255
            alpha = 1
        }

        self.init(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    /// Returns the color as "#RRGGBB" in sRGB.
    var hexString: String? {
        guard let rgb = usingColorSpace(.sRGB) else { return nil }
        let red = Int(round(max(0, min(1, rgb.redComponent)) * 255))
        let green = Int(round(max(0, min(1, rgb.greenComponent)) * 255))
        let blue = Int(round(max(0, min(1, rgb.blueComponent)) * 255))
        return String(format: "#%02X%02X%02X", red, green, blue)
    }
}

extension String {
    /// Removes control and bidirectional-override characters that can visually spoof text.
    var sanitizedForDisplay: String {
        let filtered = unicodeScalars.filter { scalar in
            switch scalar.value {
            case 0x0000...0x0008,
                 0x000B...0x001F,
                 0x007F...0x009F,
                 0x061C,
                 0x200E,
                 0x200F,
                 0x202A...0x202E,
                 0x2066...0x2069:
                return false
            default:
                return true
            }
        }
        var result = ""
        result.unicodeScalars.append(contentsOf: filtered)
        return result
    }
}
