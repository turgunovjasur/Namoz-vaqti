import Foundation
@main struct Check {
 static func main() throws {
 let items = [PersonalReminder(title: "Test", startDate: Date(timeIntervalSince1970: 0))]
 let keys = try (0..<100).map { _ in try JSONEncoder().encode(items).base64EncodedString() }
 let count = Set(keys).count
 print("Identical reminder input produced \(count) distinct task keys")
 guard count == 1 else { exit(1) }
 }
}
