import SwiftUI

struct spinner_view: View {
    @State private var turning = false
    var body: some View {
        Text(glyph.spin)
            .font(_00013_icon(16))
            .rotationEffect(.degrees(turning ? 360 : 0))
            .animation(.linear(duration: 1).repeatForever(autoreverses: false), value: turning)
            .onAppear { turning = true }
    }
}
