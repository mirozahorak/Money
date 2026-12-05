//
//  MiniChartView.swift
//  money
//

import SwiftUI

struct MiniChartView: View {
    let data: [HistoricalDataPoint]
    let lineColor: Color
    let showFill: Bool
    
    var body: some View {
        GeometryReader { geometry in
            if data.count >= 2 {
                chart(in: geometry.size)
            } else {
                EmptyView()
            }
        }
    }
    
    private func chart(in size: CGSize) -> some View {
        let width = size.width
        let height = size.height
        
        let minRate = data.map { $0.rate }.min() ?? 0
        let maxRate = data.map { $0.rate }.max() ?? 1
        let rateRange = maxRate - minRate
        
        guard rateRange > 0 else {
            return AnyView(
                Rectangle()
                    .fill(lineColor.opacity(0.3))
            )
        }
        
        let points = data.enumerated().map { index, point -> CGPoint in
            let x = width * CGFloat(index) / CGFloat(data.count - 1)
            let y = height - (height * CGFloat((point.rate - minRate) / rateRange))
            return CGPoint(x: x, y: y)
        }
        
        let path = Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            
            for point in points.dropFirst() {
                path.addLine(to: point)
            }
        }
        
        let fillPath = Path { path in
            guard let first = points.first, let last = points.last else { return }
            path.move(to: CGPoint(x: first.x, y: height))
            path.addLine(to: first)
            
            for point in points.dropFirst() {
                path.addLine(to: point)
            }
            
            path.addLine(to: CGPoint(x: last.x, y: height))
            path.closeSubpath()
        }
        
        return AnyView(
            ZStack {
                if showFill {
                    fillPath
                        .fill(lineColor.opacity(0.1))
                }
                
                path
                    .stroke(lineColor, lineWidth: 2)
                    .shadow(color: lineColor.opacity(0.3), radius: 2, x: 0, y: 1)
            }
        )
    }
}

// MARK: - Preview
#Preview {
    let sampleData = [
        HistoricalDataPoint(date: Date().addingTimeInterval(-86400 * 4), rate: 1.08),
        HistoricalDataPoint(date: Date().addingTimeInterval(-86400 * 3), rate: 1.09),
        HistoricalDataPoint(date: Date().addingTimeInterval(-86400 * 2), rate: 1.07),
        HistoricalDataPoint(date: Date().addingTimeInterval(-86400), rate: 1.10),
        HistoricalDataPoint(date: Date(), rate: 1.12)
    ]
    
    MiniChartView(data: sampleData, lineColor: .green, showFill: true)
        .frame(height: 60)
        .padding()
}
