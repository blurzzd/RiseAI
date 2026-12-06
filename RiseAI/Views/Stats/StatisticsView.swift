import SwiftData
import SwiftUI
import UIKit

struct StatisticsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\MissionHistoryRecord.completedAt, order: .reverse)])
    private var history: [MissionHistoryRecord]

    @State private var isConfirmingClear: Bool = false

    private var stats: AlarmStatisticsSnapshot {
        AlarmStore.computeStatistics(from: history)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    streakHeroCard
                    secondaryStatsRow
                    missionBreakdownCard
                    historyListCard
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(RiseTheme.background.ignoresSafeArea())
            .navigationTitle("Streaks & Stats")
            .toolbar {
                if !history.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Clear") {
                            isConfirmingClear = true
                        }
                        .foregroundStyle(RiseTheme.alertRed)
                    }
                }
            }
            .confirmationDialog(
                "Clear all local mission history and streaks?",
                isPresented: $isConfirmingClear,
                titleVisibility: .visible
            ) {
                Button("Clear History", role: .destructive) {
                    let store = AlarmStore(modelContext: modelContext)
                    try? store.clearHistory()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private var streakHeroCard: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(.white.opacity(0.2))
                    .frame(width: 72, height: 72)
                Image(systemName: "flame.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Current Morning Streak")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.9))
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(stats.currentStreakDays)")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text(stats.currentStreakDays == 1 ? "day" : "days")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.88))
                }
                Text("Best streak: \(stats.longestStreakDays) days")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))
            }
            Spacer()
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(RiseTheme.sunriseGradient)
                .shadow(color: RiseTheme.sunriseStart.opacity(0.28), radius: 16, y: 8)
        )
    }

    private var secondaryStatsRow: some View {
        HStack(spacing: 12) {
            statTile(title: "Completed", value: "\(stats.totalMissionsCompleted)", icon: "checkmark.seal.fill", color: RiseTheme.verifiedGreen)
            statTile(title: "Avg Attempts", value: stats.totalMissionsCompleted > 0 ? String(format: "%.1f", stats.averageAttempts) : "—", icon: "arrow.clockwise", color: RiseTheme.skyBlue)
            statTile(title: "Avg AI Conf", value: stats.totalMissionsCompleted > 0 ? "\(Int((stats.averageConfidence * 100).rounded()))%" : "—", icon: "sparkles", color: RiseTheme.sunriseStart)
        }
    }

    private func statTile(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .monospacedDigit()
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .riseCard(padding: 14)
    }

    private var missionBreakdownCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Mission Breakdown")
                .font(.headline)

            if stats.missionBreakdown.isEmpty {
                Text("Complete your first wake-up mission to see breakdown metrics by mission type.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                let sorted = stats.missionBreakdown.sorted { $0.value > $1.value }
                let maxCount = max(1, sorted.first?.value ?? 1)
                ForEach(sorted, id: \.key) { type, count in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label(type.title, systemImage: type.systemImage)
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text("\(count)")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(RiseTheme.elevatedSurface)
                                Capsule()
                                    .fill(RiseTheme.sunriseGradient)
                                    .frame(width: max(8, geo.size.width * CGFloat(count) / CGFloat(maxCount)))
                            }
                        }
                        .frame(height: 8)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .riseCard()
    }

    private var historyListCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Verification Log")
                .font(.headline)

            if history.isEmpty {
                Text("All verified wake-up completions are stored locally on your device.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(history) { item in
                    HStack(alignment: .top, spacing: 12) {
                        if let thumbData = item.thumbnailData, let uiImage = UIImage(data: thumbData) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 48, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else {
                            Image(systemName: item.missionType.systemImage)
                                .font(.headline)
                                .foregroundStyle(RiseTheme.verifiedGreen)
                                .frame(width: 44, height: 44)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(RiseTheme.verifiedGreen.opacity(0.14)))
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.alarmLabel)
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(item.completedAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Text(item.verificationReason)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 10) {
                                Text(item.missionType.title)
                                Text("•")
                                Text("\(Int((item.confidence * 100).rounded()))% confidence")
                                Text("•")
                                Text("\(item.attemptsCount) \(item.attemptsCount == 1 ? "attempt" : "attempts")")
                            }
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(RiseTheme.sunriseStart)
                        }
                    }
                    if item.id != history.last?.id {
                        Divider()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .riseCard()
    }
}
