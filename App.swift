import SwiftUI
import Charts

struct Record: Codable, Identifiable {
    let time: String
    let temperature: Double
    let humidity: Double
    var id: String { time }
}

@main
struct MonitorApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @AppStorage("owner") private var owner = ""
    @AppStorage("repo") private var repo = "esp32-dht11-data"
    @State private var records: [Record] = []
    @State private var status = "Nhập tên tài khoản GitHub rồi bấm Tải lại"
    private let timer = Timer.publish(every: 90, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            List {
                Section("Kho dữ liệu") {
                    TextField("Tài khoản GitHub", text: $owner)
                    TextField("Tên repository", text: $repo)
                    Button("Tải lại") { Task { await load() } }
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                }
                if let last = records.last {
                    Section("Giá trị mới nhất") {
                        row("Nhiệt độ", String(format: "%.1f °C", last.temperature))
                        row("Độ ẩm", String(format: "%.0f %%", last.humidity))
                        row("Thời điểm đo", last.time)
                    }
                    chart("Nhiệt độ (°C)", \.temperature, .orange)
                    chart("Độ ẩm (%)", \.humidity, .blue)
                    Section("Lịch sử") {
                        ForEach(records.reversed()) { r in
                            row(String(r.time.dropFirst(11).prefix(8)),
                                String(format: "%.1f °C · %.0f %%", r.temperature, r.humidity))
                        }
                    }
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .navigationTitle("Giám sát môi trường")
            .refreshable { await load() }
            .task { await load() }
            .onReceive(timer) { _ in Task { await load() } }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack { Text(label); Spacer(); Text(value).bold() }
    }

    private func chart(_ title: String, _ key: KeyPath<Record, Double>, _ color: Color) -> some View {
        Section(title) {
            Chart(Array(records.enumerated()), id: \.offset) { i, r in
                LineMark(x: .value("Lần đo", i), y: .value(title, r[keyPath: key]))
                    .foregroundStyle(color)
            }
            .frame(height: 150)
        }
    }

    private func load() async {
        let o = owner.trimmingCharacters(in: .whitespaces)
        let p = repo.trimmingCharacters(in: .whitespaces)
        guard !o.isEmpty,
              let url = URL(string: "https://api.github.com/repos/\(o)/\(p)/contents/data.json") else { return }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        req.setValue("application/vnd.github.raw+json", forHTTPHeaderField: "Accept")
        do {
            let (data, res) = try await URLSession.shared.data(for: req)
            let code = (res as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { status = "Lỗi HTTP \(code)"; return }
            records = try JSONDecoder().decode([Record].self, from: data)
            status = "Đã tải \(records.count) bản ghi"
        } catch {
            status = "Lỗi: \(error.localizedDescription)"
        }
    }
}
