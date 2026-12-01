import SwiftData
import SwiftUI

/// Monthly 共通親から渡された確定月だけを表示する。ページ切替ジェスチャーは持たない。
struct MonthlyTrackerPageView: View {
    let monthKey: String
    let todayKey: String
    @Environment(\.modelContext) private var modelContext
    @State private var state = MonthlyTrackerState()
    @State private var forcedFailure = TrackerDebugFailure.requested()
    @State private var savedSinceLoad = false
    @State private var saveEvidence = "save=none"
    @State private var readEvidence = "read=none"

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.s) {
            Text("HABIT TRACKER")
                .font(DesignTokens.Fonts.heading)
                .accessibilityIdentifier("monthlyTrackerMonth")
                .accessibilityValue(monthKey)
            if let problem = state.problem {
                problemView(problem)
            }
            if state.monthKey == monthKey, let content = state.content {
                if content.columns.isEmpty {
                    Text("この月の習慣はありません")
                        .font(DesignTokens.Fonts.bodyText)
                        .accessibilityIdentifier("monthlyTrackerEmpty")
                    Spacer()
                } else {
                    grid(content)
                }
            } else if state.problem == nil {
                ProgressView("習慣を読み込み中")
                Spacer()
            } else {
                Spacer()
            }
        }
        .foregroundStyle(DesignTokens.ink)
        .padding(.horizontal, DesignTokens.Spacing.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            #if DEBUG
            if TrackerDebugFailure.diagnosticsEnabled {
                Text(saveEvidence + " | " + readEvidence)
                    .font(.caption2)
                    .frame(width: 1, height: 1)
                    .clipped()
                    .opacity(0.01)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("trackerOperationEvidence")
            }
            #endif
        }
        .onAppear { state.load(monthKey: monthKey, read: readContent) }
        .onChange(of: monthKey) { _, key in state.load(monthKey: key, read: readContent) }
    }

    private func problemView(_ problem: MonthlyTrackerState.Problem) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.s) {
            Text(problemMessage(problem))
                .font(DesignTokens.Fonts.bodyText)
                .accessibilityIdentifier("monthlyTrackerError")
            Button("再試行") {
                state.retry(todayKey: todayKey, write: writeCheck, read: readContent)
            }
            .buttonStyle(.bordered)
            .tint(DesignTokens.accent)
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityIdentifier("monthlyTrackerRetry")
        }
    }

    private func problemMessage(_ problem: MonthlyTrackerState.Problem) -> String {
        switch problem {
        case .read: return "習慣を読み込めませんでした"
        case .save: return "チェックを保存できませんでした"
        case .savedButReloadFailed: return "チェックは保存しましたが、再読み込みできませんでした"
        }
    }

    private func grid(_ content: MonthlyTrackerContent) -> some View {
        MonthlyTrackerGridView(content: content, monthKey: monthKey, todayKey: todayKey,
                               interactionEnabled: state.problem == nil) { habitID, date in
            state.toggle(habitID: habitID, dateKey: date, todayKey: todayKey,
                         write: writeCheck, read: readContent)
        }
    }

    private func readContent(_ key: String) throws -> MonthlyTrackerContent {
        if forcedFailure == "read" || (forcedFailure == "reload" && savedSinceLoad) {
            forcedFailure = nil
            throw TrackerDebugFailure.forced
        }
        do {
            let content = try JournalStore(context: modelContext).monthlyTrackerContent(monthKey: key)
            if TrackerDebugFailure.diagnosticsEnabled {
                let checks = content.checks.map { $0.habitID.uuidString + ":" + $0.dateKey }.sorted().joined(separator: ",")
                readEvidence = "read=success month=" + key + " checks=" + checks
            }
            savedSinceLoad = false
            return content
        } catch {
            if TrackerDebugFailure.diagnosticsEnabled { readEvidence = "read=failure month=" + key + " " + error.localizedDescription }
            throw error
        }
    }

    private func writeCheck(_ habitID: UUID, _ date: String) throws -> Bool {
        if forcedFailure == "save" {
            forcedFailure = nil
            throw TrackerDebugFailure.forced
        }
        do {
            let done = try JournalStore(context: modelContext).toggleHabit(habitID: habitID, dateKey: date)
            if TrackerDebugFailure.diagnosticsEnabled {
                saveEvidence = "save=success habit=\(habitID) date=\(date) done=\(done)"
            }
            savedSinceLoad = true
            return done
        } catch {
            if TrackerDebugFailure.diagnosticsEnabled { saveEvidence = "save=failure " + error.localizedDescription }
            throw error
        }
    }
}

/// 既存の月移動テストと同様、明示引数・Debug・メモリ内ストアだけで1回失敗させる。
enum TrackerDebugFailure: Error {
    case forced
    static var diagnosticsEnabled: Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("-inMemoryStore") && arguments.contains("-trackerDiagnostics")
        #else
        return false
        #endif
    }
    static func requested() -> String? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-inMemoryStore"),
              let index = arguments.firstIndex(of: "-failTracker"),
              index + 1 < arguments.count else { return nil }
        let mode = arguments[index + 1]
        return ["read", "save", "reload"].contains(mode) ? mode : nil
        #else
        return nil
        #endif
    }
}
