import SwiftUI

// Orthographic projection of flared panels. Surface normals drive the side lighting.
private struct Shell {
    var yaw: Double
    func vertex(_ side: Double, _ t: Double, _ z: Double) -> SIMD3<Double> {
        let flare = 7 * pow(1 - t, 4) + 1.8 * pow(t, 3)
        let width = 15 + flare + 2 * sin(z * .pi) - 2.5 * sin(t * .pi)
        let x = side * width + 1.8 * sin(t * 4 + z * 2)
        let y = 10 + t * 148 + (1-t) * (3 * sin(z * .pi) - 2*z)
        return SIMD3(x, y, (z - 0.5) * (92 + 12 * pow(1-t,3)) + 6*sin(t * .pi))
    }
    func project(_ v: SIMD3<Double>) -> CGPoint {
        let depth = v.z*cos(yaw) - v.x*sin(yaw)
        return CGPoint(x:72 + v.x*cos(yaw) + v.z*sin(yaw), y:v.y - depth * 0.115)
    }
    func point(_ s: Double, _ t: Double, _ z: Double) -> CGPoint { project(vertex(s,t,z)) }
    func strip(_ side: Double, from a: Double, to b: Double) -> Path {
        var path = Path()
        for i in 0...32 {
            let p = point(side, Double(i)/32, a)
            if i == 0 { path.move(to:p) } else { path.addLine(to:p) }
        }
        for i in (0...32).reversed() { path.addLine(to:point(side, Double(i)/32, b)) }
        path.closeSubpath()
        return path
    }
    func shade(_ t: Double, _ z: Double) -> Color {
        let p = vertex(1,t,z)
        let u = vertex(1,t+0.001,z)-p, v = vertex(1,t,z+0.001)-p
        let dy = -(u.x/u.y), dz = -(v.x/v.z)
        let light = (0.62 - dy * 0.68 - dz * 0.4) / sqrt(1+dy*dy+dz*dz)
        let rim = 0.13*exp(-13*z) + 0.12*exp(-17*(1-z))
        let s = min(1.0, 0.34 + light * 0.74 + rim - 0.13*t + 0.055*cos(z*5+t*4))
        return Color(red:s*0.96,green:s*0.98,blue:min(1,s+0.04))
    }
}

private struct ConsoleBody: View, Animatable, Equatable {
    var yaw: Double
    var animatableData: Double {
        get { yaw }
        set { yaw = newValue }
    }
    var body: some View {
        Canvas { g, _ in
            let mesh = Shell(yaw:yaw)
            let dark = Color(white:0.035)
            func line(_ points:[CGPoint], _ color:Color, _ width:Double) {
                var p = Path(); p.addLines(points)
                g.stroke(p,with:.color(color),style:StrokeStyle(lineWidth:width,lineCap:.round))
            }
            g.drawLayer { layer in
                layer.addFilter(.blur(radius:5))
                layer.fill(Path(ellipseIn:CGRect(x:10,y:154,width:124,height:16)),with:.color(.black.opacity(0.65)))
            }
            for y in [158,155] {
                let base = Path(ellipseIn:CGRect(x:22,y:y,width:100,height:12))
                g.fill(base,with:.linearGradient(Gradient(colors:[dark,Color(white:y == 155 ? 0.33 : 0.13),dark]),startPoint:CGPoint(x:22,y:0),endPoint:CGPoint(x:122,y:0)))
            }
            let rear = mesh.strip(-1,from:0,to:1)
            g.fill(rear,with:.linearGradient(Gradient(colors:[.white,Color(white:0.49),dark]),startPoint:mesh.point(-1,0,0),endPoint:mesh.point(-1,0.3,0.8)))
            g.stroke(rear,with:.color(.white.opacity(0.85)),lineWidth:1.3)
            func core(_ u:Double,_ t:Double) -> CGPoint {
                mesh.point(u * 0.88,0.046+t*0.954,0.034+0.012*cos(u*1.57))
            }
            var top = Path()
            top.addLines([core(-1,0),mesh.point(-0.88,0.046,0.96),mesh.point(0.88,0.046,0.96),core(1,0)])
            top.closeSubpath()
            g.fill(top,with:.color(dark))
            for i in 0..<30 {
                let z = Double(i)*0.029+0.06
                line([mesh.point(-0.86,0.046,z),mesh.point(0.82,0.046,z)],Color(white:0.26),0.65)
            }
            for i in 0..<48 {
                let u = Double(i)/24 - 1
                let value = 0.04 + 0.12*exp(-pow((u+0.53)*4,2)) + 0.06*exp(-pow((u-0.65)*7,2))
                line((0...32).map { core(u,Double($0)/32) },Color(white:value),1.08)
            }
            for i in 1...36 {
                let t = Double(i)/39
                line([mesh.point(-1,t,0.01),core(-1,t)],Color(white:0.12),1.2)
            }
            for (y,w,h) in [(0.40,2.2,5.6),(0.47,2.7,7.0),(0.88,1.4,6.0)] {
                let p = core(0,y)
                let port = Path(roundedRect:CGRect(x:p.x-w/2,y:p.y,width:w,height:h),cornerRadius:w/3)
                g.fill(port,with:.color(.black))
                g.stroke(port,with:.color(.white.opacity(0.36)),lineWidth:0.45)
            }
            // Overlap adjacent strips slightly to avoid subpixel seams on Retina displays.
            for j in 0..<68 {
                let z = Double(j)/68
                let colors = (0...8).map { mesh.shade(Double($0)/8,z) }
                g.fill(mesh.strip(1,from:z,to:min(1,z+0.027)),with:.linearGradient(Gradient(colors:colors),startPoint:mesh.point(1,0,z),endPoint:mesh.point(1,1,z)))
            }
            line((0...32).map { mesh.point(1,Double($0)/32,0) },.white.opacity(0.95),1.45)
            line((0...32).map { mesh.point(1,0,Double($0)/32) },.white.opacity(0.75),0.8)
            line((0...32).map { mesh.point(1,0.35,Double($0)/32) },dark.opacity(0.86),0.85)
            line((0...32).map { mesh.point(1,0.36,Double($0)/32) },.white.opacity(0.68),0.5)
        }
    }
}

struct ConsoleArt: View {
    let phase: RelayPhase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var revealed = false
    @State private var sweep = false
    private var yaw: Double { reduced || revealed ? 0.64 : 0.38 }
    var body: some View {
        ZStack {
            ConsoleBody(yaw:yaw).equatable()
            let mesh = Shell(yaw:yaw)
            let led = Path { path in
                path.addLines((0...40).map { mesh.point(0.86,0.70 - Double($0)*0.016,0.012) })
            }
            let color: Color = phase == .starting ? .blue : .white
            let lit = phase == .running || phase == .starting
            let end: CGFloat = phase == .starting && !reduced && !sweep ? 0.04 : 1
            ZStack {
                led.trim(from:0,to:end).stroke(color,lineWidth:5).blur(radius:4)
                led.trim(from:0,to:end).stroke(phase == .starting ? Color.cyan : .white,style:StrokeStyle(lineWidth:1.4,lineCap:.round))
            }
            .opacity(lit ? 0.95 : 0)
            .animation(reduced ? nil : .easeInOut(duration:0.48),value:phase)
            .task(id:phase) {
                sweep = false
                if phase == .starting && !reduced {
                    try? await Task.sleep(nanoseconds:25_000_000)
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration:0.75)) { sweep = true }
                }
            }
        }
        .frame(width:144,height:174)
        .opacity(revealed || reduced ? 1 : 0)
        .onAppear { withAnimation(reduced ? nil : .easeOut(duration:0.52)) { revealed = true } }
        .accessibilityHidden(true)
    }
}
