import Foundation

/// Settings are changed on a copy until "저장". Meanwhile the app may change others itself (by voice, the monthly limit):
/// both count, only what was changed on the copy replaces the running value. Checked before every build (ios/Checks/Reading).
enum ThreeWay {
    /// - Returns: `live` with everything in which `draft` differs from `base`; nil when that could not be worked out
    static func merged<Value: Codable>(draft: Value, base: Value, live: Value) -> Value? {
        guard let new = fields(draft), let old = fields(base), var result = fields(live) else { return nil }
        Set(new.keys).union(old.keys).filter { !isSame(new[$0], old[$0]) }.forEach { result[$0] = new[$0] }
        return (try? JSONSerialization.data(withJSONObject: result)).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private static func fields<Value: Codable>(_ value: Value) -> [String: Any]? {
        (try? JSONEncoder().encode(value)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    private static func isSame(_ one: Any?, _ other: Any?) -> Bool {
        // A set is written in any order
        if let one = one as? [String], let other = other as? [String] { return Set(one) == Set(other) }
        guard let one = one as? NSObject, let other = other as? NSObject else { return one == nil && other == nil }
        return one == other
    }
}
