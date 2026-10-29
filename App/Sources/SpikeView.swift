import AlarmKit
import SwiftUI

// Màn thử P1: kiểm AlarmKit khi app ký bằng Apple ID free qua SideStore. Bỏ sau khi xong P1.

nonisolated struct SpikeMetadata: AlarmMetadata {}

@MainActor
@Observable
final class SpikeModel {
    var log: [String] = []
    var authState = "chưa hỏi"

    private let vnTimeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!

    func requestAuthorization() async {
        do {
            let state = try await AlarmManager.shared.requestAuthorization()
            authState = "\(state)"
            append("Quyền AlarmKit: \(state)")
        } catch {
            append("Lỗi xin quyền: \(error)")
        }
    }

    func scheduleAlarm(after seconds: TimeInterval) async {
        let fireDate = Date.now.addingTimeInterval(seconds)
        do {
            _ = try await AlarmManager.shared.schedule(id: UUID(), configuration: Self.configuration(at: fireDate))
            append("Đã hẹn: \(describe(fireDate))")
        } catch {
            append("Lỗi hẹn: \(error)")
        }
    }

    // Hẹn liên tục tới khi AlarmKit báo maximumLimitReached, rồi huỷ hết số vừa hẹn.
    func measureLimit() async {
        var ids: [Alarm.ID] = []
        let start = Date.now.addingTimeInterval(30 * 24 * 3600)
        var result = "không chạm giới hạn sau 500 báo thức"
        for i in 0..<500 {
            let id = UUID()
            do {
                _ = try await AlarmManager.shared.schedule(
                    id: id, configuration: Self.configuration(at: start.addingTimeInterval(Double(i) * 60)))
                ids.append(id)
            } catch AlarmManager.AlarmError.maximumLimitReached {
                result = "giới hạn là \(ids.count) báo thức (cộng các báo thức đang có)"
                break
            } catch {
                result = "lỗi sau \(ids.count) báo thức: \(error)"
                break
            }
        }
        for id in ids { try? AlarmManager.shared.cancel(id: id) }
        append("Đo giới hạn: \(result)")
    }

    func listAlarms() {
        let alarms = (try? AlarmManager.shared.alarms) ?? []
        append("Đang có \(alarms.count) báo thức")
        for alarm in alarms {
            if case .fixed(let date) = alarm.schedule {
                append("  \(alarm.state): \(describe(date))")
            } else {
                append("  \(alarm.state)")
            }
        }
    }

    func cancelAll() {
        let alarms = (try? AlarmManager.shared.alarms) ?? []
        for alarm in alarms { try? AlarmManager.shared.cancel(id: alarm.id) }
        append("Đã huỷ \(alarms.count) báo thức")
    }

    nonisolated private static func configuration(at date: Date) -> AlarmManager.AlarmConfiguration<SpikeMetadata> {
        let alert = AlarmPresentation.Alert(
            title: "Uống thuốc (thử)",
            stopButton: AlarmButton(text: "Đã uống", textColor: .white, systemImageName: "checkmark"),
            secondaryButton: AlarmButton(text: "Hoãn 1 phút", textColor: .white, systemImageName: "zzz"),
            secondaryButtonBehavior: .countdown)
        let attributes = AlarmAttributes<SpikeMetadata>(
            presentation: AlarmPresentation(alert: alert, countdown: .init(title: "Đang hoãn")),
            tintColor: .pink)
        return AlarmManager.AlarmConfiguration(
            countdownDuration: .init(preAlert: nil, postAlert: 60),
            schedule: .fixed(date),
            attributes: attributes)
    }

    private func describe(_ date: Date) -> String {
        "\(format(date, in: vnTimeZone)) giờ VN, \(format(date, in: .current)) giờ máy (\(TimeZone.current.identifier))"
    }

    private func format(_ date: Date, in timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = timeZone
        formatter.dateFormat = "dd/MM HH:mm:ss"
        return formatter.string(from: date)
    }

    private func append(_ line: String) {
        log.insert("[\(format(.now, in: vnTimeZone))] \(line)", at: 0)
    }
}

struct SpikeView: View {
    @State private var model = SpikeModel()

    var body: some View {
        NavigationStack {
            List {
                Section("AlarmKit (quyền: \(model.authState))") {
                    Button("1. Xin quyền báo thức") { Task { await model.requestAuthorization() } }
                    Button("2. Báo thức sau 1 phút") { Task { await model.scheduleAlarm(after: 60) } }
                    Button("3. Báo thức sau 5 phút") { Task { await model.scheduleAlarm(after: 300) } }
                    Button("Xem báo thức đang hẹn") { model.listAlarms() }
                    Button("Đo giới hạn số báo thức") { Task { await model.measureLimit() } }
                    Button("Huỷ tất cả", role: .destructive) { model.cancelAll() }
                }
                Section("Nhật ký") {
                    ForEach(Array(model.log.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.footnote.monospaced())
                    }
                }
            }
            .navigationTitle("Thử AlarmKit")
        }
    }
}
