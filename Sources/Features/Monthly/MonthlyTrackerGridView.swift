import Observation
import SwiftUI

/// 表示上は4領域、操作対象は本体の1つだけ。保存と画面移動は親へ委譲する。
struct MonthlyTrackerGridView: View {
    let content: MonthlyTrackerContent
    let monthKey: String
    let todayKey: String
    let interactionEnabled: Bool
    let toggle: (UUID, String) -> Void

    @ScaledMetric(relativeTo: .body) private var scaledCellWidth: CGFloat = 44
    @ScaledMetric(relativeTo: .body) private var scaledDateWidth: CGFloat = 64
    @ScaledMetric(relativeTo: .caption) private var captionLineHeight: CGFloat = 16
    @State private var scroll = TrackerGridScroll()
    @State private var positioned = false

    var body: some View {
        GeometryReader { geometry in
            let cellWidth = max(44, scaledCellWidth)
            // 大きい文字でも、日付列が本体1列分を押し出さないようにする。
            let dateWidth = max(44, min(max(64, scaledDateWidth), geometry.size.width - cellWidth))
            let rowHeight = max(cellWidth, captionLineHeight * 2 + 8)
            let headerHeight = max(44, captionLineHeight * 2 + 16)
            let bodyWidth = max(0, geometry.size.width - dateWidth)
            let bodyHeight = max(0, geometry.size.height - headerHeight)
            let dates = DateKey.dayKeys(inMonth: monthKey)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("日付")
                        .font(DesignTokens.Fonts.subText)
                        .frame(width: dateWidth, height: headerHeight)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilitySortPriority(2)
                        .accessibilityIdentifier("trackerDateHeader")
                    TrackerHabitHeaders(columns: content.columns, cellWidth: cellWidth,
                                        height: headerHeight, viewportWidth: bodyWidth, scroll: scroll)
                }
                HStack(spacing: 0) {
                    TrackerDates(dates: dates, todayKey: todayKey, width: dateWidth,
                                 rowHeight: rowHeight, viewportHeight: bodyHeight, scroll: scroll)
                    ScrollViewReader { proxy in
                        ScrollView([.horizontal, .vertical]) {
                            TrackerCheckRows(content: content, dates: dates, monthKey: monthKey,
                                             todayKey: todayKey, cellWidth: cellWidth,
                                             rowHeight: rowHeight, interactionEnabled: interactionEnabled,
                                             toggle: toggle)
                        }
                        .defaultScrollAnchor(.topLeading, for: .alignment)
                        .accessibilityIdentifier("monthlyTrackerGrid")
                        // このクロージャーはStoreへ触れず、小さい追従表示だけを更新する。
                        // insetを含む原点で正規化し、バウンス中の負値もそのまま反映する。
                        .onScrollGeometryChange(for: CGPoint.self) { geometry in
                            CGPoint(x: geometry.contentOffset.x + geometry.contentInsets.leading,
                                    y: geometry.contentOffset.y + geometry.contentInsets.top)
                        } action: { _, point in
                            scroll.offset = point
                        }
                        .onAppear {
                            guard !positioned else { return }
                            positioned = true
                            let target = DateKey.monthKey(ofDayKey: todayKey) == monthKey
                                ? todayKey : dates.first ?? ""
                            proxy.scrollTo("trackerDay-" + target, anchor: UnitPoint(x: 0, y: 0.5))
                        }
                    }
                    .frame(width: bodyWidth, height: bodyHeight)
                }
            }
        }
        // 追従表示に独立した補間を入れない。親のMonthly表示状態は更新しない。
        .transaction { $0.animation = nil }
    }
}

/// offsetの購読は見出しと日付に限定。本体のセルはこの値を読まない。
@Observable
private final class TrackerGridScroll {
    var offset = CGPoint.zero
}

private struct TrackerHabitHeaders: View {
    let columns: [MonthlyTrackerContent.Column]
    let cellWidth: CGFloat
    let height: CGFloat
    let viewportWidth: CGFloat
    let scroll: TrackerGridScroll

    var body: some View {
        let x = scroll.offset.x
        HStack(spacing: 0) {
            ForEach(Array(columns.enumerated()), id: \.element.id) { index, column in
                Text(column.shortLabel.isEmpty ? column.name : column.shortLabel)
                    .font(DesignTokens.Fonts.subText)
                    .lineLimit(2)
                    .frame(width: max(0, cellWidth - 8))
                    .frame(width: cellWidth, height: height)
                    .accessibilityLabel(column.name)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilitySortPriority(1)
                    .accessibilityIdentifier("trackerHabitHeader-" + column.id.uuidString)
                    .accessibilityHidden(CGFloat(index) * cellWidth - x < -1
                        || CGFloat(index + 1) * cellWidth - x > viewportWidth + 1)
            }
        }
        .frame(width: CGFloat(columns.count) * cellWidth, height: height, alignment: .leading)
        .offset(x: -x)
        .frame(width: viewportWidth, height: height, alignment: .leading)
        .clipped()
    }
}

private struct TrackerDates: View {
    let dates: [String]
    let todayKey: String
    let width: CGFloat
    let rowHeight: CGFloat
    let viewportHeight: CGFloat
    let scroll: TrackerGridScroll
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    var body: some View {
        let y = scroll.offset.y
        VStack(spacing: 0) {
            ForEach(Array(dates.enumerated()), id: \.element) { index, date in
                Text(dayLabel(date))
                    .font(DesignTokens.Fonts.subText)
                    .lineLimit(2)
                    .frame(width: max(0, width - 8))
                    .frame(width: width, height: rowHeight)
                    .background(date == todayKey ? DesignTokens.todayBand : Color.clear)
                    .accessibilityIdentifier("trackerDate-" + date)
                    // 各チェックが完全な日付を読むため、VoiceOverでは重複させない。
                    .accessibilityHidden(voiceOverEnabled || CGFloat(index) * rowHeight - y < -1
                        || CGFloat(index + 1) * rowHeight - y > viewportHeight + 1)
            }
        }
        .frame(width: width, height: CGFloat(dates.count) * rowHeight, alignment: .top)
        .offset(y: -y)
        .frame(width: width, height: viewportHeight, alignment: .top)
        .clipped()
    }

    private func dayLabel(_ date: String) -> String {
        let weekdays = ["日", "月", "火", "水", "木", "金", "土"]
        let weekday = DateKey.weekday(ofDayKey: date).map { weekdays[$0.rawValue - 1] } ?? ""
        return String(Int(date.suffix(2)) ?? 0) + " " + weekday
    }
}

private struct TrackerCheckRows: View {
    let content: MonthlyTrackerContent
    let dates: [String]
    let monthKey: String
    let todayKey: String
    let cellWidth: CGFloat
    let rowHeight: CGFloat
    let interactionEnabled: Bool
    let toggle: (UUID, String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(dates, id: \.self) { date in
                HStack(spacing: 0) {
                    ForEach(content.columns) { column in
                        checkButton(column, date: date)
                    }
                }
                .background(date == todayKey ? DesignTokens.todayBand : Color.clear)
                .id("trackerDay-" + date)
            }
        }
    }

    private func checkButton(_ column: MonthlyTrackerContent.Column, date: String) -> some View {
        let done = content.checks.contains(.init(habitID: column.id, dateKey: date))
        let allowed = MonthlyTrackerRules.mayToggle(dateKey: date, monthKey: monthKey, todayKey: todayKey)
        return Button {
            toggle(column.id, date)
        } label: {
            Text(done ? "■" : "□")
                .font(DesignTokens.Fonts.bodyText)
                .frame(width: cellWidth, height: rowHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(allowed ? DesignTokens.accent : DesignTokens.inkSub)
        .overlay(Rectangle().stroke(DesignTokens.grid, lineWidth: 0.5).allowsHitTesting(false))
        .disabled(!allowed || !interactionEnabled)
        .accessibilityLabel(date + " " + column.name)
        .accessibilityValue(done ? "チェック済み" : "未チェック")
        .accessibilityHint(allowed ? "タップでチェックを切り替え" : "未来の日付は変更できません")
        .accessibilityIdentifier("trackerCell-" + column.id.uuidString + "-" + date)
    }
}
