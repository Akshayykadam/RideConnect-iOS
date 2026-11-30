import SwiftUI

struct ProfileChartView: View {
    let points: [GPSPointModel]
    let valueExtractor: (GPSPointModel) -> Double
    let unit: String
    let lineColor: Color
    let gradientColors: [Color]
    
    @State private var smoothedValues: [Double] = []
    @State private var minVal: Double = 0.0
    @State private var maxVal: Double = 0.0
    @State private var range: Double = 0.1
    @State private var totalMinutes: Int = 0
    
    // Touch Scrubbing state
    @State private var activeTouchX: CGFloat? = nil
    @State private var draggedValue: Double? = nil
    @State private var draggedTimeText: String? = nil
    
    init(points: [GPSPointModel], valueExtractor: @escaping (GPSPointModel) -> Double, unit: String, lineColor: Color, gradientColors: [Color]) {
        self.points = points.sorted { $0.timestamp < $1.timestamp }
        self.valueExtractor = valueExtractor
        self.unit = unit
        self.lineColor = lineColor
        self.gradientColors = gradientColors
    }
    
    var body: some View {
        ZStack {
            // Background & Border Box
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.11))
            
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
            
            VStack(spacing: 4) {
                // Header: MAX badge or live touch scrub value inside the card
                HStack(spacing: 6) {
                    if let val = draggedValue, let timeText = draggedTimeText {
                        HStack(spacing: 10) {
                            Text("\(String(format: "%.1f", val)) \(unit)")
                                .foregroundColor(lineColor)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                            Text("• \(timeText)")
                                .foregroundColor(Color.white.opacity(0.55))
                                .font(.system(size: 11, weight: .medium))
                        }
                    } else {
                        Spacer()
                        HStack(spacing: 4) {
                            Text(KTMString("chart_max_label").uppercased())
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(Color.white.opacity(0.45))
                            Text("\(Int(maxVal)) \(unit)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundColor(lineColor)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(lineColor.opacity(0.12))
                        .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .frame(height: 24)
                
                // Unified Chart Box
                ZStack {
                
                // Content Overlay using GeometryReader for precise relative spacing
                GeometryReader { geo in
                    let paddingLeft: CGFloat = 36
                    let paddingBottom: CGFloat = 16
                    let paddingTop: CGFloat = 8
                    let paddingRight: CGFloat = 8
                    
                    let chartW = geo.size.width - paddingLeft - paddingRight
                    let chartH = geo.size.height - paddingTop - paddingBottom
                    
                    let visualPointCount = 250
                    let step = max(1, smoothedValues.count / visualPointCount)
                    let visualValues = smoothedValues.enumerated().filter { $0.offset % step == 0 || $0.offset == smoothedValues.count - 1 }.map { $0.element }
                    let visualPoints = points.enumerated().filter { $0.offset % step == 0 || $0.offset == points.count - 1 }.map { $0.element }
                    
                    let dragGesture = DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let x = value.location.x
                            let relativeX = x - paddingLeft
                            let pct = min(max(relativeX / chartW, 0.0), 1.0)
                            let index = Int(pct * CGFloat(visualValues.count - 1))
                            if index >= 0 && index < visualValues.count {
                                self.activeTouchX = x
                                self.draggedValue = visualValues[index]
                                
                                let pt = visualPoints[index]
                                if let start = points.first?.timestamp {
                                    let diff = pt.timestamp.timeIntervalSince(start)
                                    let minutes = Int(diff / 60)
                                    let seconds = Int(diff.truncatingRemainder(dividingBy: 60))
                                    self.draggedTimeText = String(format: "%02d:%02d", minutes, seconds)
                                }
                            }
                        }
                        .onEnded { _ in
                            self.activeTouchX = nil
                            self.draggedValue = nil
                            self.draggedTimeText = nil
                        }
                    
                    ZStack(alignment: .topLeading) {
                        // 1. Grid Line (centered vertically in chart area)
                        Path { path in
                            let midY = paddingTop + (chartH / 2)
                            path.move(to: CGPoint(x: paddingLeft, y: midY))
                            path.addLine(to: CGPoint(x: paddingLeft + chartW, y: midY))
                        }
                        .stroke(KTMColors.surfaceHighlight.opacity(0.18), lineWidth: 1)
                        
                        // 2. Y-Axis Labels
                        VStack(alignment: .leading, spacing: 0) {
                            Text(String(format: "%.0f", maxVal))
                            Spacer()
                            Text(String(format: "%.0f", minVal + (maxVal - minVal) / 2))
                            Spacer()
                            Text(String(format: "%.0f", minVal))
                        }
                        .font(KTMFonts.labelSmall(size: 8))
                        .foregroundColor(KTMColors.textTertiary)
                        .frame(width: paddingLeft - 6, height: chartH, alignment: .leading)
                        .padding(.leading, 8)
                        .padding(.top, paddingTop)
                        
                        // 3. Chart Path (drawn inside the specific chart area)
                        if visualValues.count >= 2 {
                            let xStep = chartW / CGFloat(visualValues.count - 1)
                            
                            // Fill Path
                            Path { path in
                                let firstY = paddingTop + chartH - CGFloat((visualValues[0] - minVal) / range) * chartH
                                path.move(to: CGPoint(x: paddingLeft, y: paddingTop + chartH))
                                path.addLine(to: CGPoint(x: paddingLeft, y: firstY))
                                
                                var prevPoint = CGPoint(x: paddingLeft, y: firstY)
                                for i in 1..<visualValues.count {
                                    let v = visualValues[i]
                                    let x = paddingLeft + CGFloat(i) * xStep
                                    let y = paddingTop + chartH - CGFloat((v - minVal) / range) * chartH
                                    let controlPoint1 = CGPoint(x: prevPoint.x + (x - prevPoint.x) / 2, y: prevPoint.y)
                                    let controlPoint2 = CGPoint(x: prevPoint.x + (x - prevPoint.x) / 2, y: y)
                                    
                                    path.addCurve(to: CGPoint(x: x, y: y), control1: controlPoint1, control2: controlPoint2)
                                    prevPoint = CGPoint(x: x, y: y)
                                }
                                path.addLine(to: CGPoint(x: paddingLeft + chartW, y: paddingTop + chartH))
                                path.closeSubpath()
                            }
                            .fill(
                                LinearGradient(
                                    gradient: Gradient(colors: gradientColors),
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            
                            // Main Sharp Stroke
                            Path { path in
                                let firstY = paddingTop + chartH - CGFloat((visualValues[0] - minVal) / range) * chartH
                                path.move(to: CGPoint(x: paddingLeft, y: firstY))
                                
                                var prevPoint = CGPoint(x: paddingLeft, y: firstY)
                                for i in 1..<visualValues.count {
                                    let v = visualValues[i]
                                    let x = paddingLeft + CGFloat(i) * xStep
                                    let y = paddingTop + chartH - CGFloat((v - minVal) / range) * chartH
                                    let controlPoint1 = CGPoint(x: prevPoint.x + (x - prevPoint.x) / 2, y: prevPoint.y)
                                    let controlPoint2 = CGPoint(x: prevPoint.x + (x - prevPoint.x) / 2, y: y)
                                    
                                    path.addCurve(to: CGPoint(x: x, y: y), control1: controlPoint1, control2: controlPoint2)
                                    prevPoint = CGPoint(x: x, y: y)
                                }
                            }
                            .stroke(lineColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        }
                        
                        // 3.5. Vertical Touch Indicator Line & Intersection circle
                        if let touchX = activeTouchX {
                            Path { path in
                                path.move(to: CGPoint(x: touchX, y: paddingTop))
                                path.addLine(to: CGPoint(x: touchX, y: paddingTop + chartH))
                            }
                            .stroke(lineColor, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                            
                            if let val = draggedValue {
                                let y = paddingTop + chartH - CGFloat((val - minVal) / range) * chartH
                                Circle()
                                    .fill(lineColor)
                                    .frame(width: 8, height: 8)
                                    .shadow(color: lineColor.opacity(0.8), radius: 4)
                                    .position(x: touchX, y: y)
                            }
                        }
                        
                        // 4. X-Axis Labels (aligned at the bottom)
                        HStack(spacing: 0) {
                            Text("0m")
                            Spacer()
                            Text("\(totalMinutes / 2)m")
                            Spacer()
                            Text("\(totalMinutes)m")
                        }
                        .font(KTMFonts.labelSmall(size: 8))
                        .foregroundColor(KTMColors.textTertiary)
                        .frame(width: chartW)
                        .padding(.leading, paddingLeft)
                        .padding(.top, paddingTop + chartH + 2)
                    }
                    .contentShape(Rectangle())
                    .gesture(dragGesture)
                }
                }
                .frame(height: 145)
            }
        }
        .onAppear {
            computeData()
        }
    }
    
    private func computeData() {
        guard !points.isEmpty else { return }
        
        let values = points.map { valueExtractor($0) }
        
        // Calculate step size based on 250 points for high-resolution smooth curves
        let visualPointCount = 250
        let step = max(1, points.count / visualPointCount)
        
        // The moving average window should match the downsampling step to act as a proper low-pass filter
        let windowSize = max(12, step * 2)
        
        var smoothed: [Double] = []
        for index in 0..<points.count {
            let start = max(0, index - windowSize)
            let end = min(points.count - 1, index + windowSize)
            var sum = 0.0
            for i in start...end {
                sum += values[i]
            }
            smoothed.append(sum / Double(end - start + 1))
        }
        
        self.smoothedValues = smoothed
        self.maxVal = values.max() ?? 0.0
        self.minVal = values.min() ?? 0.0
        self.range = max(0.1, maxVal - minVal)
        
        if let first = points.first?.timestamp, let last = points.last?.timestamp {
            let duration = last.timeIntervalSince(first)
            self.totalMinutes = max(1, Int(duration / 60.0))
        }
    }
}
