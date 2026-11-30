import Foundation

/// A rank exam the player has unlocked. Standards are bodyweight-relative.
struct RankExam: Identifiable, Hashable {
    let id: String
    let rank: String
    let lift: String
    let bodyweightMultiple: Double
    /// The player's bodyweight in lb, if they've entered it.
    let bodyweight: Double?

    var targetWeight: Int? { bodyweight.map { Int(($0 * bodyweightMultiple).rounded()) } }

    var standard: String {
        "\(rank)-rank \(lift.lowercased()) · \(bodyweightMultiple.formatted(.number.precision(.fractionLength(1...2))))× bodyweight"
    }

    var requiresSpotter: Bool {
        lift.localizedCaseInsensitiveContains("bench")
    }

    func withBodyweight(_ bodyweight: Double?) -> RankExam {
        RankExam(id: id, rank: rank, lift: lift, bodyweightMultiple: bodyweightMultiple, bodyweight: bodyweight)
    }
}

extension RankExam {
    static let sample = RankExam(id: "d-bench", rank: "D", lift: "Bench", bodyweightMultiple: 1.0, bodyweight: 185)
}
