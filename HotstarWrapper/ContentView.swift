import SwiftUI

struct ContentView: View {
    @State private var state = BrowserState()

    var body: some View {
        VStack(spacing: 0) {
            if state.isLoading {
                ProgressView().progressViewStyle(.linear)
            }
            WebView(state: state)
            HStack(spacing: 20) {
                Button { state.goBack() } label: { Image(systemName: "chevron.backward") }
                    .disabled(!state.canGoBack)
                Button { state.goForward() } label: { Image(systemName: "chevron.forward") }
                    .disabled(!state.canGoForward)
                Button { state.goHome() } label: { Image(systemName: "house") }
                Button {
                    if state.isLoading { state.webView?.stopLoading() } else { state.webView?.reload() }
                } label: {
                    Image(systemName: state.isLoading ? "xmark" : "arrow.clockwise")
                }
                Spacer()
                Text(state.title)
                    .font(.footnote).lineLimit(1).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .ignoresSafeArea(.container, edges: .bottom)
    }
}

#Preview { ContentView() }
