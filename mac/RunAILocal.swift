import SwiftUI
import AppKit

extension Font {
    static func arial(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom("Arial", size: size).weight(weight)
    }
}


struct CheckItem: Identifiable {
    let id: String
    let ok: Bool
    let detail: String
}

enum Screen {
    case architecture
    case checking
    case ready
    case blocked
    case installing
    case success
    case failed
    case removing
    case removed
}

let stepTitles: [Int: String] = [
    1: "Installing required tools",
    2: "Creating the local Kubernetes cluster",
    3: "Installing the ingress controller",
    4: "Installing Prometheus",
    5: "Installing simulated GPUs",
    6: "Creating TLS certificates and namespaces",
    7: "Installing the Run:ai control plane",
    8: "Waiting for the Run:ai UI",
    9: "Configuring cluster DNS",
    10: "Registering the cluster",
    11: "Installing the Run:ai cluster services",
    12: "Fitting services to this laptop",
    13: "Waiting for the cluster to connect",
    14: "Verifying login",
    15: "Installing agentgateway",
    16: "Verifying the agent gateway",
]

let checkTitles: [String: String] = [
    "docker": "Docker",
    "kind": "kind",
    "kubectl": "kubectl",
    "helm": "Helm",
    "brew": "Homebrew",
    "docker-engine": "Docker engine",
    "cpus": "Mac CPUs",
    "memory": "Mac memory",
    "disk": "Free disk space",
    "network": "Image registries",
    "ports": "Ports 80 and 443",
    "cluster": "Local cluster",
    "runai": "Run:ai",
    "agentgateway": "agentgateway",
]

let resourceCheckIds = ["brew", "cpus", "memory", "disk", "network", "ports"]
let componentCheckIds = ["docker", "kind", "kubectl", "helm", "cluster", "runai", "agentgateway"]

@MainActor
final class InstallerModel: ObservableObject {
    @Published var screen: Screen = .architecture
    @Published var checks: [CheckItem] = []
    @Published var step = 0
    @Published var total = 16
    @Published var gatewayURL = ""
    @Published var gatewayKeyA = ""
    @Published var gatewayKeyB = ""
    @Published var demoRunning = false
    @Published var demoResult = ""
    @Published var detail = ""
    @Published var percent = 0
    @Published var failure = ""
    @Published var url = ""
    @Published var username = ""
    @Published var password = ""
    @Published var logText = ""
    @Published var logCopied = false
    @Published var estimateSeconds = 18 * 60
    @Published var remainingSeconds = 18 * 60
    private var installStarted: Date?

    nonisolated let script: String
    nonisolated let progressFile: String
    private var timer: Timer?
    private var process: Process?

    init() {
        let resources = Bundle.main.resourcePath ?? ""
        script = resources + "/install-runai-full.sh"
        progressFile = NSHomeDirectory() + "/.runai-local/app-progress"
    }

    nonisolated func environment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["HOME"] = NSHomeDirectory()
        env["NO_COLOR"] = "1"
        env["NO_OPEN"] = "1"
        env["RUNAI_PROGRESS_FILE"] = progressFile
        return env
    }

    nonisolated func runScript(_ args: [String], extra: [String: String] = [:]) -> (Int32, String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = [script] + args
        var env = environment()
        extra.forEach { env[$0.key] = $0.value }
        proc.environment = env
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        do {
            try proc.run()
        } catch {
            return (1, error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        return (proc.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }

    func startChecks() {
        screen = .checking
        checks = []
        url = ""
        username = ""
        password = ""
        gatewayURL = ""
        gatewayKeyA = ""
        gatewayKeyB = ""
        demoResult = ""
        DispatchQueue.global(qos: .userInitiated).async {
            let (_, output) = self.runScript(["check"])
            let items = Self.parseChecks(output)
            DispatchQueue.main.async {
                self.checks = items
                let blockingIds = Set(["cpus", "memory", "disk", "network", "ports"])
                let blocking = items.contains { !$0.ok && blockingIds.contains($0.id) }
                if blocking {
                    self.screen = .blocked
                } else {
                    self.screen = .ready
                }
                if self.screen == .ready, let creds = self.readCredentials() {
                    self.applyCredentials(creds)
                }
            }
        }
    }

    nonisolated static func parseChecks(_ output: String) -> [CheckItem] {
        output.split(separator: "\n").compactMap { line in
            let text = String(line)
            guard text.hasPrefix("CHECK ") else { return nil }
            func value(_ key: String) -> String {
                guard let range = text.range(of: key + "=") else { return "" }
                let rest = text[range.upperBound...]
                if key == "detail" { return String(rest) }
                return String(rest.split(separator: " ").first ?? "")
            }
            return CheckItem(id: value("id"), ok: value("ok") == "1", detail: value("detail"))
        }
    }

    func autoInstallWhenReady() {
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] timer in
            Task { @MainActor in
                guard let self else { timer.invalidate(); return }
                if self.screen == .ready {
                    timer.invalidate()
                    self.startInstall()
                } else if self.screen == .blocked {
                    timer.invalidate()
                }
            }
        }
    }

    var canDelete: Bool {
        componentCheckIds.contains { id in
            checks.first(where: { $0.id == id })?.ok == true
        }
    }

    func startInstall() {
        screen = .installing
        step = 0
        percent = 0
        detail = "Starting the installation"
        failure = ""
        estimateSeconds = 18 * 60
        remainingSeconds = estimateSeconds
        installStarted = Date()
        try? FileManager.default.createDirectory(atPath: NSHomeDirectory() + "/.runai-local", withIntermediateDirectories: true)
        try? "STATE=running\nSTEP=0\nTOTAL=16\nTITLE=\nDETAIL=starting\nPERCENT=0\n".write(toFile: progressFile, atomically: true, encoding: .utf8)
        launch(["install"])
    }

    func startDelete() {
        screen = .removing
        detail = "Removing the installation"
        launch(["delete"], extra: ["YES": "1"])
    }

    private func launch(_ args: [String], extra: [String: String] = [:]) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = [script] + args
        var env = environment()
        extra.forEach { env[$0.key] = $0.value }
        proc.environment = env
        let log = NSHomeDirectory() + "/.runai-local/logs/app-run.log"
        try? FileManager.default.createDirectory(atPath: NSHomeDirectory() + "/.runai-local/logs", withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: log, contents: nil)
        if let handle = FileHandle(forWritingAtPath: log) {
            proc.standardOutput = handle
            proc.standardError = handle
        }
        process = proc
        proc.terminationHandler = { [weak self] finished in
            DispatchQueue.main.async {
                self?.finish(code: finished.terminationStatus, action: args.first ?? "")
            }
        }
        do {
            try proc.run()
        } catch {
            failure = error.localizedDescription
            screen = .failed
            return
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
    }

    private func poll() {
        guard let text = try? String(contentsOfFile: progressFile, encoding: .utf8) else { return }
        var values: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1)
            if parts.count == 2 { values[String(parts[0])] = String(parts[1]) }
        }
        step = Int(values["STEP"] ?? "0") ?? step
        total = Int(values["TOTAL"] ?? "14") ?? total
        percent = Int(values["PERCENT"] ?? "0") ?? percent
        let title = values["TITLE"] ?? ""
        let extra = values["DETAIL"] ?? ""
        if screen == .installing || screen == .removing {
            detail = title.isEmpty ? extra : title
            if !extra.isEmpty && extra != title { detail += " · " + extra }
        }
        if screen == .installing, let installStarted {
            let elapsed = Int(Date().timeIntervalSince(installStarted))
            remainingSeconds = max(0, estimateSeconds - elapsed)
        }
        refreshLog()
    }

    func refreshLog() {
        let path = NSHomeDirectory() + "/.runai-local/logs/latest.log"
        guard let log = try? String(contentsOfFile: path, encoding: .utf8) else { return }
        if log != logText {
            logText = log
            logCopied = false
        }
    }

    func copyLog() {
        refreshLog()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(logText, forType: .string)
        logCopied = true
    }

    private func finish(code: Int32, action: String) {
        timer?.invalidate()
        timer = nil
        poll()
        if action == "delete" {
            url = ""
            username = ""
            password = ""
            gatewayURL = ""
            gatewayKeyA = ""
            gatewayKeyB = ""
            demoResult = ""
            screen = code == 0 ? .removed : .failed
            if code != 0 { failure = "Removal failed. See the log for details." }
            return
        }
        if code == 0, let creds = readCredentials() {
            applyCredentials(creds)
            percent = 100
            screen = .success
            if let link = URL(string: url) { NSWorkspace.shared.open(link) }
        } else {
            let progress = (try? String(contentsOfFile: progressFile, encoding: .utf8)) ?? ""
            if let line = progress.split(separator: "\n").first(where: { $0.hasPrefix("DETAIL=") }) {
                failure = String(line.dropFirst("DETAIL=".count))
            } else {
                failure = "The installation stopped. You can try again."
            }
            screen = .failed
        }
    }

    func readCredentials() -> (String, String, String, String, String, String)? {
        let (code, output) = runScript(["credentials"])
        guard code == 0 else { return nil }
        var url = ""
        var username = ""
        var password = ""
        var gatewayURL = ""
        var gatewayKeyA = ""
        var gatewayKeyB = ""
        for line in output.split(separator: "\n") {
            if line.hasPrefix("URL=") { url = String(line.dropFirst(4)) }
            if line.hasPrefix("USER=") { username = String(line.dropFirst(5)) }
            if line.hasPrefix("PASSWORD=") { password = String(line.dropFirst(9)) }
            if line.hasPrefix("GATEWAY_URL=") { gatewayURL = String(line.dropFirst(12)) }
            if line.hasPrefix("GATEWAY_KEY_A=") { gatewayKeyA = String(line.dropFirst(14)) }
            if line.hasPrefix("GATEWAY_KEY_B=") { gatewayKeyB = String(line.dropFirst(14)) }
        }
        guard !url.isEmpty, !username.isEmpty, !password.isEmpty else { return nil }
        return (url, username, password, gatewayURL, gatewayKeyA, gatewayKeyB)
    }

    func applyCredentials(_ creds: (String, String, String, String, String, String)) {
        url = creds.0
        username = creds.1
        password = creds.2
        gatewayURL = creds.3
        gatewayKeyA = creds.4
        gatewayKeyB = creds.5
    }

    func copyPassword() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(password, forType: .string)
    }

    func openGUI() {
        if let link = URL(string: url) { NSWorkspace.shared.open(link) }
    }

    func runGatewayDemo() {
        demoRunning = true
        demoResult = "Running the agentgateway demo…"
        DispatchQueue.global(qos: .userInitiated).async {
            let (code, output) = self.runScript(["demo-gateway"])
            DispatchQueue.main.async {
                self.demoRunning = false
                let lines = output.split(separator: "\n").map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                self.demoResult = code == 0
                    ? (lines.last ?? "Gateway demo passed.")
                    : (lines.last ?? "The gateway demo failed.")
            }
        }
    }
}

struct InstallerView: View {
    @StateObject private var model = InstallerModel()
    @State private var componentsOpen = false
    @State private var logOpen = true

    private var drawerNeedsScroll: Bool {
        componentsOpen && model.screen == .architecture
    }

    private var logScreen: Bool {
        model.screen == .installing || model.screen == .removing || model.screen == .failed
    }

    var body: some View {
        let cap = InstallerWindow.height
        VStack(alignment: .leading, spacing: 16) {
            header
            Divider()
            content(scrollingComponents: drawerNeedsScroll)
        }
        .padding(16)
        .font(.arial(13))
        .frame(width: 780, alignment: .topLeading)
        .frame(height: drawerNeedsScroll || (logScreen && logOpen) ? cap : nil, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: !(drawerNeedsScroll || (logScreen && logOpen)))
        .background(InstallerWindowSizer(maxHeight: cap + 32))
        .onAppear {
            if CommandLine.arguments.contains("--auto-install") {
                model.startChecks()
                model.autoInstallWhenReady()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("run:ai.local")
                .font(.arial(26, weight: .semibold))
            Text("Installs Homebrew when it is missing, then Docker, kind, kubectl, Helm, the full Run:ai platform, and agentgateway on this Mac. When it finishes, the login details and the gateway demo keys are shown here.")
                .font(.arial(13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func content(scrollingComponents: Bool) -> some View {
        switch model.screen {
        case .architecture:
            architectureView(scrollingComponents: scrollingComponents)
        case .checking:
            statusLine("Checking what this installation needs…")
        case .ready, .blocked:
            checksView
        case .installing:
            progressView(title: "Installation in progress")
        case .removing:
            VStack(alignment: .leading, spacing: 12) {
                statusLine("Removing Run:ai, Docker, kind, kubectl, and Helm…")
                logPanel
            }
            .frame(maxWidth: .infinity, maxHeight: logOpen ? .infinity : nil, alignment: .topLeading)
        case .success:
            successView
        case .failed:
            failureView
        case .removed:
            VStack(alignment: .leading, spacing: 12) {
                Text("Run:ai, Docker, kind, kubectl, and Helm were removed from this Mac.").font(.arial(15, weight: .semibold))
                Button("Check again") { model.startChecks() }
            }
        }
    }

    private func architectureView(scrollingComponents: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What will be installed")
                .font(.arial(13, weight: .semibold))
            Text("Each box sits inside the box around it. Docker Desktop runs on this Mac, and every Run:ai and agentgateway service runs as a container inside Docker.")
                .font(.arial(13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            architectureDiagram
            componentsDrawer(scrolling: scrollingComponents)
            HStack {
                Spacer()
                Button("Continue") { model.startChecks() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: scrollingComponents ? .infinity : nil, alignment: .topLeading)
    }

    private func componentsDrawer(scrolling: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    componentsOpen.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: componentsOpen ? "chevron.down" : "chevron.right")
                        .font(.arial(11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12)
                    Text("Components")
                        .font(.arial(13, weight: .semibold))
                    Spacer()
                    Text(componentsOpen ? "Hide" : "Show")
                        .font(.arial(12))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if componentsOpen {
                Divider()
                if scrolling {
                    ScrollView {
                        componentNotes
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    componentNotes
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: scrolling && componentsOpen ? .infinity : nil, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.28)))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var componentNotes: some View {
        VStack(alignment: .leading, spacing: 8) {
            componentNote("shippingbox.fill", Color(red: 0.10, green: 0.45, blue: 0.78), "Docker Desktop", "Installed on this Mac. It runs the containers. The Kubernetes node itself is one Docker container named runai-full-control-plane.")
            componentNote("terminal.fill", Color(red: 0.20, green: 0.36, blue: 0.62), "kind, kubectl, and Helm", "These commands stay on the Mac. kind creates the Docker container that holds the cluster. kubectl and Helm install the services into it.")
            componentNote("arrow.triangle.branch", Color(red: 0.05, green: 0.52, blue: 0.55), "Ingress", "A container inside the cluster. It receives browser traffic from ports 80 and 443 on this Mac.")
            componentNote("chart.xyaxis.line", Color(red: 0.78, green: 0.45, blue: 0.08), "Prometheus", "Containers inside the cluster that collect metrics. Grafana and Alertmanager stay off on this laptop.")
            componentNote("cpu.fill", Color(red: 0.46, green: 0.72, blue: 0.00), "Simulated GPUs", "Containers inside the cluster. The fake GPU operator presents 4 NVIDIA-A10 GPUs without a physical GPU.")
            componentNote("square.grid.2x2.fill", Color(red: 0.18, green: 0.55, blue: 0.24), "Run:ai control plane", "Containers inside the cluster. They provide the interface, users, projects, and cluster registration.")
            componentNote("server.rack", Color(red: 0.28, green: 0.38, blue: 0.72), "Run:ai cluster services", "Containers inside the same cluster. They connect it to the control plane and run the workloads.")
            componentNote("lock.shield.fill", Color(red: 0.42, green: 0.32, blue: 0.62), "Local certificate", "Created on this Mac. The interface is served at https://runai.localhost. The same certificate covers gateway.runai.localhost.")
            componentNote("point.3.connected.trianglepath.dotted", Color(red: 0.10, green: 0.48, blue: 0.42), "agentgateway", "Containers inside the cluster. The gateway checks an API key, applies a token budget, and sends the request to a local mock model. It is reached at https://gateway.runai.localhost.")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var architectureDiagram: some View {
        VStack(alignment: .leading, spacing: 4) {
            diagramBox("globe", Color(red: 0.12, green: 0.42, blue: 0.78), "Browser and demo requests on this Mac", "Run:ai at https://runai.localhost. Gateway at https://gateway.runai.localhost")
            diagramArrow(Color(red: 0.12, green: 0.42, blue: 0.78))
            nestBox("laptopcomputer", Color(red: 0.25, green: 0.32, blue: 0.42), "This Mac", "kind, kubectl, and Helm are commands on the Mac") {
                nestBox("shippingbox.fill", Color(red: 0.10, green: 0.45, blue: 0.78), "Docker Desktop", "Runs on this Mac and hosts the containers") {
                    nestBox("cube.fill", Color(red: 0.16, green: 0.38, blue: 0.62), "Docker container", "runai-full-control-plane, the Kubernetes node") {
                        nestBox("circle.hexagongrid.fill", Color(red: 0.22, green: 0.36, blue: 0.70), "Kubernetes cluster runai-full", "The services below run as containers inside this node") {
                            containerChip("arrow.triangle.branch", Color(red: 0.05, green: 0.52, blue: 0.55), "Ingress", "Ports 80 and 443")
                            HStack(alignment: .top, spacing: 8) {
                                containerChip("square.grid.2x2.fill", Color(red: 0.18, green: 0.55, blue: 0.24), "Run:ai control plane", "Interface, users, projects")
                                containerChip("server.rack", Color(red: 0.28, green: 0.38, blue: 0.72), "Run:ai cluster", "Workloads")
                            }
                            HStack(alignment: .top, spacing: 8) {
                                containerChip("chart.xyaxis.line", Color(red: 0.78, green: 0.45, blue: 0.08), "Prometheus", "Metrics")
                                containerChip("cpu.fill", Color(red: 0.46, green: 0.72, blue: 0.00), "Simulated GPUs", "4 × NVIDIA-A10")
                            }
                            containerChip("point.3.connected.trianglepath.dotted", Color(red: 0.10, green: 0.48, blue: 0.42), "agentgateway", "API keys, token budget, local model")
                        }
                    }
                }
            }
        }
    }

    private func nestBox<Content: View>(_ icon: String, _ color: Color, _ title: String, _ detail: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.arial(12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(color)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.arial(12, weight: .semibold))
                    Text(detail)
                        .font(.arial(11))
                        .foregroundStyle(.secondary)
                }
            }
            content()
                .padding(.leading, 6)
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.08))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(color.opacity(0.45), lineWidth: 1.5))
    }

    private func containerChip(_ icon: String, _ color: Color, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.arial(12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(color)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.arial(12, weight: .semibold))
                Text(detail)
                    .font(.arial(11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .textBackgroundColor))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(color.opacity(0.4)))
    }

    private func diagramArrow(_ color: Color) -> some View {
        Image(systemName: "arrow.down")
            .font(.arial(13, weight: .semibold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
    }

    private func diagramBox(_ icon: String, _ color: Color, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: icon)
                .font(.arial(16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(color)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.arial(13, weight: .semibold))
                Text(detail)
                    .font(.arial(12))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.10))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(color.opacity(0.35)))
    }

    private func componentNote(_ icon: String, _ color: Color, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.arial(13, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.arial(13, weight: .semibold))
                Text(detail)
                    .font(.arial(12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func statusLine(_ text: String) -> some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text(text)
        }
    }

    private var checksView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.screen == .ready ? "You can install. Missing tools, including Homebrew and Docker, are installed first." : "Something is missing before installation.")
                .font(.arial(13, weight: .semibold))
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Resources")
                        .font(.arial(13, weight: .semibold))
                    ForEach(resourceCheckIds, id: \.self) { id in
                        if let item = model.checks.first(where: { $0.id == id }) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(item.ok ? "✓" : "–")
                                    .foregroundStyle(item.ok ? Color.green : Color.secondary)
                                    .font(.arial(14, weight: .bold))
                                    .frame(width: 16, alignment: .leading)
                                Text(checkTitles[item.id] ?? item.id)
                                    .frame(width: 160, alignment: .leading)
                                Text(item.detail)
                                    .foregroundStyle(.secondary)
                                    .font(.arial(12))
                                Spacer()
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Components to install")
                        .font(.arial(13, weight: .semibold))
                    ForEach(componentCheckIds, id: \.self) { id in
                        if let item = model.checks.first(where: { $0.id == id }) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(checkTitles[item.id] ?? item.id)
                                    .frame(width: 160, alignment: .leading)
                                Text(item.ok ? "Installed" : "Not installed")
                                    .foregroundStyle(.primary)
                                if item.ok && !item.detail.isEmpty && item.detail != "Installed" && item.detail != "found" {
                                    Text(item.detail)
                                        .foregroundStyle(.secondary)
                                        .font(.arial(12))
                                }
                                Spacer()
                            }
                        }
                    }
                }
            }
            if !model.username.isEmpty && model.screen == .ready {
                Text("Run:ai and agentgateway are already installed. You can install again, or open the login details.")
                    .font(.arial(12))
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Back") { model.screen = .architecture }
                Button("Check again") { model.startChecks() }
                Spacer()
                if !model.password.isEmpty && model.screen == .ready {
                    Button("Show login details") {
                        model.screen = .success
                    }
                }
                Button("Start installation") { model.startInstall() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.screen != .ready)
                Button("Delete everything") { model.startDelete() }
                    .disabled(!model.canDelete)
            }
        }
    }

    private func progressView(title: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.arial(13, weight: .semibold))
            Text("Estimated time: about 18 minutes")
                .font(.arial(13))
            Text(model.remainingSeconds > 0 ? "Time left: \(clock(model.remainingSeconds))" : "Still installing")
                .font(.arial(13, weight: .medium))
            ProgressView(value: Double(model.percent), total: 100)
            Text("Step \(model.step) of \(model.total)")
                .font(.arial(13, weight: .medium))
            Text(model.detail)
                .font(.arial(13))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(1...model.total, id: \.self) { index in
                    HStack {
                        Text(index < model.step || model.percent == 100 ? "✓" : (index == model.step ? "●" : "○"))
                            .foregroundStyle(stepMarkColor(index))
                        Text(stepTitles[index] ?? "Step \(index)")
                        Spacer()
                    }
                    .font(.arial(13))
                }
            }
            logPanel
        }
        .frame(maxWidth: .infinity, maxHeight: logOpen ? .infinity : nil, alignment: .topLeading)
    }

    private func stepMarkColor(_ index: Int) -> Color {
        if index < model.step || model.percent == 100 { return Color.green }
        if index == model.step { return Color.accentColor }
        return Color.secondary
    }

    private var logPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { logOpen.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: logOpen ? "chevron.down" : "chevron.right")
                            .font(.arial(11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 12)
                        Text("Log")
                            .font(.arial(12, weight: .semibold))
                        Spacer()
                        Text(logOpen ? "Hide" : "Show")
                            .font(.arial(12))
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button(model.logCopied ? "Copied" : "Copy log") { model.copyLog() }
                    .disabled(model.logText.isEmpty)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            if logOpen {
                Divider()
                ScrollViewReader { proxy in
                    ScrollView {
                        Text(displayedLog)
                            .font(.arial(11))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .id("log-end")
                    }
                    .onChange(of: model.logText) { _, _ in
                        proxy.scrollTo("log-end", anchor: .bottom)
                    }
                    .onAppear {
                        proxy.scrollTo("log-end", anchor: .bottom)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: logOpen ? 150 : nil, maxHeight: logOpen ? .infinity : nil)
        .background(Color(nsColor: .textBackgroundColor))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.28)))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var displayedLog: String {
        if model.logText.isEmpty { return "Waiting for log output…" }
        let normalized = model.logText.replacingOccurrences(of: "\r", with: "\n")
        return normalized.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            let text = String(line)
            if text.count <= 220 { return text }
            return String(text.prefix(220)) + " …"
        }.joined(separator: "\n")
    }

    private var successView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Installation finished successfully")
                .font(.arial(17, weight: .semibold))
            Text("The Run:ai interface opened in the browser. Sign in with the username and password below. The agentgateway demo uses a local mock model, so it does not need a paid API key.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            labeled("Address", model.url)
            labeled("Username", model.username)
            VStack(alignment: .leading, spacing: 6) {
                Text("Password").font(.arial(13, weight: .semibold))
                Text(model.password)
                    .font(.arial(14))
                    .textSelection(.enabled)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .textBackgroundColor))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.3)))
            }
            if !model.gatewayURL.isEmpty {
                labeled("Gateway", model.gatewayURL)
                labeled("Team A key", model.gatewayKeyA)
                labeled("Team B key", model.gatewayKeyB)
                Text("A request with no key returns 401. Team A can call the local model. Team B has a small token budget and returns 429 after that budget is used.")
                    .font(.arial(12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("The site uses a local certificate. If the browser shows a warning, continue to the site.")
                .font(.arial(12))
                .foregroundStyle(.secondary)
            if !model.demoResult.isEmpty {
                Text(model.demoResult)
                    .font(.arial(12))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Copy password") { model.copyPassword() }
                Button("Open Run:ai") { model.openGUI() }
                    .keyboardShortcut(.defaultAction)
                if !model.gatewayURL.isEmpty {
                    Button(model.demoRunning ? "Running demo…" : "Run gateway demo") { model.runGatewayDemo() }
                        .disabled(model.demoRunning)
                }
                Spacer()
                Button("Delete everything") { model.startDelete() }
            }
        }
    }

    private var failureView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Installation did not finish").font(.arial(17, weight: .semibold))
            Text(model.failure).foregroundStyle(.red)
            logPanel
            HStack {
                Button("Check again") { model.startChecks() }
                Button("Try again") { model.startInstall() }
                Spacer()
                Button("Delete everything") { model.startDelete() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: logOpen ? .infinity : nil, alignment: .topLeading)
    }

    private func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private func labeled(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.arial(13, weight: .semibold))
            Text(value)
                .font(.arial(14))
                .textSelection(.enabled)
        }
    }
}

enum InstallerWindow {
    static var height: CGFloat {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return 760 }
        let visible = screens.map(\.visibleFrame.height).min() ?? 760
        let full = screens.map(\.frame.height).min() ?? visible
        return max(480, min(full * 0.95, visible) - 32)
    }
}

struct InstallerWindowSizer: NSViewRepresentable {
    var maxHeight: CGFloat

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { Self.apply(view.window, maxHeight: maxHeight) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { Self.apply(view.window, maxHeight: maxHeight) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { Self.apply(nsView.window, maxHeight: maxHeight) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { Self.apply(nsView.window, maxHeight: maxHeight) }
    }

    static func apply(_ window: NSWindow?, maxHeight: CGFloat) {
        guard let window else { return }
        let screen = window.screen ?? NSScreen.screens.min(by: { $0.visibleFrame.height < $1.visibleFrame.height }) ?? NSScreen.main
        guard let screen else { return }
        let visibleHeight = screen.visibleFrame.height
        let limit = min(maxHeight, screen.frame.height * 0.95, visibleHeight)
        var frame = window.frame
        if abs(frame.height - limit) > 0.5 && frame.height > limit {
            let top = frame.maxY
            frame.size.height = limit
            frame.origin.y = top - limit
            window.setFrame(frame, display: true)
        }
        let visible = screen.visibleFrame
        if window.frame.maxY > visible.maxY || window.frame.minY < visible.minY {
            var fitted = window.frame
            if fitted.maxY > visible.maxY { fitted.origin.y = visible.maxY - fitted.height }
            if fitted.minY < visible.minY { fitted.origin.y = visible.minY }
            window.setFrame(fitted, display: true)
        }
        window.minSize = NSSize(width: 780, height: 240)
        window.maxSize = NSSize(width: 780, height: limit)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        AboutPanel.install()
    }
}

extension NSApplication {
    @objc func runai_orderFrontStandardAboutPanel(_ sender: Any?) {
        AboutPanel.show()
    }

    @objc func runai_orderFrontStandardAboutPanel(options: [NSApplication.AboutPanelOptionKey: Any]) {
        AboutPanel.show()
    }
}

@main
struct RunAILocalApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup("run:ai.local") {
            InstallerView()
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About run:ai.local") {
                    AboutPanel.show()
                }
            }
        }
    }
}

enum AboutPanel {
    private static var window: NSWindow?
    private static var installed = false

    static func install() {
        guard !installed else { return }
        installed = true
        let pairs: [(Selector, Selector)] = [
            (#selector(NSApplication.orderFrontStandardAboutPanel(_:)), #selector(NSApplication.runai_orderFrontStandardAboutPanel(_:))),
            (#selector(NSApplication.orderFrontStandardAboutPanel(options:)), #selector(NSApplication.runai_orderFrontStandardAboutPanel(options:)))
        ]
        for (original, replacement) in pairs {
            guard let originalMethod = class_getInstanceMethod(NSApplication.self, original),
                  let replacementMethod = class_getInstanceMethod(NSApplication.self, replacement) else { continue }
            method_exchangeImplementations(originalMethod, replacementMethod)
        }
    }

    static func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let hosting = NSHostingController(rootView: AboutView())
        let window = NSWindow(contentViewController: hosting)
        window.title = "About run:ai.local"
        window.styleMask = [.titled, .closable]
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = .white
        window.isReleasedWhenClosed = false
        window.setContentSize(hosting.view.fittingSize)
        window.center()
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct AboutView: View {
    var body: some View {
        VStack(spacing: 14) {
            if let logo = waisssoftLogo {
                Image(nsImage: logo)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 210)
                    .accessibilityLabel("WAISSSOFT")
            }
            Text("run:ai.local")
                .font(.arial(15, weight: .semibold))
                .foregroundStyle(Color.black)
            Text("Version \(appVersion)")
                .font(.arial(12))
                .foregroundStyle(Color.black.opacity(0.62))
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 22)
        .frame(width: 320)
        .background(Color.white)
        .preferredColorScheme(.light)
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private var waisssoftLogo: NSImage? {
        guard let url = Bundle.main.url(forResource: "waisssoft-logo", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }
}
