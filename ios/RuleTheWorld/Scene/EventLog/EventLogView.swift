import SwiftUI

struct EventLogView: View {
    @State var model: EventLogViewModel

    var body: some View {
        List {
            if let message = model.message {
                Section {
                    Text(message)
                        .foregroundStyle(.red)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
            }
            ForEach(model.sections) { section in
                Section {
                    ForEach(section.items) { item in
                        HStack(spacing: 12) {
                            if let icon = item.icon {
                                RankIcon(name: icon, rarity: item.rarity, size: 36)
                            } else if let systemIcon = item.systemIcon {
                                Image(systemName: systemIcon)
                                    .font(.system(size: 28))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 36, height: 36)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.text)
                                    .font(.subheadline)
                                if let timestamp = item.timestamp {
                                    Text(timestamp.formatted(date: .omitted, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    }
                } header: {
                    if let date = section.date {
                        Text(date.formatted(.dateTime.weekday(.wide).month(.wide).day().year()))
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Activity")
        .overlay {
            if model.items.isEmpty && model.hasLoaded && model.message == nil {
                ContentUnavailableView("No recent activity", systemImage: "clock")
            }
        }
        .task { await model.load() }
        .refreshable { await model.load() }
    }
}
