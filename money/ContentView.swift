import SwiftUI

struct ContentView: View {
    let viewModel: DashboardViewModel
    var body: some View { DashboardView(viewModel: viewModel) }
}
