import SwiftUI

struct RestaurantHubView: View {
    @State private var showAdd = false
    /// Rows missing an address or pin, and rows waiting on her review, from the
    /// server's one count. Nil until it answers; hidden if it cannot.
    @State private var counts: (missing: Int, toVerify: Int)?

    var body: some View {
        ZStack {
            Color.sunBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                SerifNavHeader("Restaurants")

                List {
                    NavigationLink(destination: MyRestaurantsView()) {
                        hubCell(icon: "fork.knife", title: "My Restaurants", subtitle: "Browse & filter your guide")
                    }
                    .listRowBackground(Color.sunSurface)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))

                    Button { showAdd = true } label: {
                        hubCell(icon: "plus.circle", title: "Add Restaurant", subtitle: "Log a new spot")
                    }
                    .listRowBackground(Color.sunSurface)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))

                    if let counts, counts.missing + counts.toVerify > 0 {
                        Text(reviewLine(counts))
                            .font(.system(size: 14, weight: .regular, design: .serif))
                            .foregroundStyle(Color.sunSecondary)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 10, leading: 20, bottom: 6, trailing: 20))
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showAdd) { AddRestaurantView(onSaved: { await loadCounts() }) }
        .task { await loadCounts() }
    }

    private func loadCounts() async {
        if let c = try? await AroundTownService.shared.incompleteCounts() { counts = c }
    }

    private func reviewLine(_ c: (missing: Int, toVerify: Int)) -> String {
        var parts: [String] = []
        if c.missing > 0 { parts.append("\(c.missing) need an address") }
        if c.toVerify > 0 { parts.append("\(c.toVerify) to review") }
        return parts.joined(separator: " · ")
    }

    private func hubCell(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(.title2, design: .serif))
                .foregroundStyle(Color.sunAccent)
                .frame(width: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .serif))
                    .foregroundStyle(Color.sunText)
                Text(subtitle)
                    .font(.system(size: 15, weight: .regular, design: .serif))
                    .foregroundStyle(Color.sunSecondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold, design: .serif))
                .foregroundStyle(Color.sunSecondary)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(Color.sunSurface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
