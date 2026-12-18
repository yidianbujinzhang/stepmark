import SwiftUI
import UIKit
import MapKit
import CoreLocation

// MARK: - 地图快照（用于分享卡片）

enum MapSnapshotRenderer {
    /// 把轨迹渲染成一张带起终点标记的地图图片；没有轨迹时返回 nil
    static func makeImage(track: [TrackPoint], size: CGSize) async -> UIImage? {
        let coords = track.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
        guard coords.count >= 2 else { return nil }

        let options = MKMapSnapshotter.Options()
        options.region = region(for: coords)
        options.size = size
        options.showsBuildings = false
        options.pointOfInterestFilter = .excludingAll

        let snapshotter = MKMapSnapshotter(options: options)
        let snapshot: MKMapSnapshotter.Snapshot? = await withCheckedContinuation { continuation in
            snapshotter.start(with: DispatchQueue.main) { snap, _ in
                continuation.resume(returning: snap)
            }
        }
        guard let snapshot else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            snapshot.image.draw(at: .zero)
            let cg = ctx.cgContext
            let points = coords.map { snapshot.point(for: $0) }
            guard let first = points.first, let last = points.last else { return }

            cg.setLineCap(.round)
            cg.setLineJoin(.round)

            // 白色描边打底
            cg.setStrokeColor(UIColor(red: 0.96, green: 0.98, blue: 1.0, alpha: 0.9).cgColor)
            cg.setLineWidth(7)
            cg.beginPath()
            cg.move(to: first)
            for p in points.dropFirst() { cg.addLine(to: p) }
            cg.strokePath()

            // 品牌绿轨迹线
            cg.setStrokeColor(UIColor(red: 0.235, green: 0.890, blue: 0.545, alpha: 1).cgColor)
            cg.setLineWidth(4)
            cg.beginPath()
            cg.move(to: first)
            for p in points.dropFirst() { cg.addLine(to: p) }
            cg.strokePath()

            // 起点 / 终点
            drawDot(cg, at: first, color: UIColor(red: 0.235, green: 0.890, blue: 0.545, alpha: 1))
            drawDot(cg, at: last, color: UIColor(red: 1.0, green: 0.361, blue: 0.478, alpha: 1))
        }
    }

    private static func drawDot(_ cg: CGContext, at point: CGPoint, color: UIColor) {
        let outer = CGRect(x: point.x - 8, y: point.y - 8, width: 16, height: 16)
        cg.setFillColor(UIColor.white.cgColor)
        cg.fillEllipse(in: outer)
        cg.setFillColor(color.cgColor)
        cg.fillEllipse(in: outer.insetBy(dx: 3, dy: 3))
    }

    /// 根据轨迹包围盒生成带留白的地图区域
    static func region(for coords: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        guard let first = coords.first else {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 39.9042, longitude: 116.4074),
                span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
            )
        }
        var minLat = first.latitude
        var maxLat = first.latitude
        var minLon = first.longitude
        var maxLon = first.longitude
        for c in coords {
            minLat = min(minLat, c.latitude)
            maxLat = max(maxLat, c.latitude)
            minLon = min(minLon, c.longitude)
            maxLon = max(maxLon, c.longitude)
        }
        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLon + maxLon) / 2
        )
        let latDelta = max((maxLat - minLat) * 1.5, 0.002)
        let lonDelta = max((maxLon - minLon) * 1.5, 0.002)
        return MKCoordinateRegion(
            center: center,
            span: MKCoordinateSpan(latitudeDelta: latDelta, longitudeDelta: lonDelta)
        )
    }
}

// MARK: - 分享卡片（390×560，ImageRenderer 导出 3x PNG）

struct ShareCardView: View {
    let session: WorkoutSession
    var mapImage: UIImage?

    static let cardWidth: CGFloat = 390
    static let cardHeight: CGFloat = 560
    static let mapWidth: CGFloat = 346
    static let mapHeight: CGFloat = 196

    // 分享卡固定深色风格，不随系统深浅色变化
    private static let ink = Color(red: 0.957, green: 0.969, blue: 0.980)
    private static let dim = Color(red: 0.545, green: 0.588, blue: 0.659)
    private static let cardSurface = Color(red: 0.078, green: 0.102, blue: 0.133)
    private static let cardSurface2 = Color(red: 0.110, green: 0.145, blue: 0.188)

    private var paceText: String {
        guard session.distanceMeters > 10, session.duration > 0 else { return "—" }
        return Fmt.pace(session.duration / session.distanceMeters * 1000)
    }

    private var trackText: String {
        let count = session.track?.count ?? 0
        return count >= 2 ? "轨迹共 \(count) 个点" : "本次未记录轨迹"
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(red: 0.043, green: 0.059, blue: 0.078)
            LinearGradient(
                colors: [Color.brand.opacity(0.24), Color.clear],
                startPoint: .topLeading,
                endPoint: .center
            )

            VStack(alignment: .leading, spacing: 0) {
                // 顶栏
                HStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .fill(Color.brandGradient)
                            .frame(width: 26, height: 26)
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.ink)
                    }
                    Text("步迹 StepMark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Self.ink)
                    Spacer()
                    Text(Fmt.shortDay(session.start))
                        .font(.system(size: 11))
                        .foregroundStyle(Self.dim)
                }

                // 类型 + 时长
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(session.type.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.brand)
                    Text(Fmt.durationCN(session.duration))
                        .font(.system(size: 12))
                        .foregroundStyle(Self.dim)
                }
                .padding(.top, 12)

                // 大距离数字
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text(Fmt.km(session.distanceMeters))
                        .font(.system(size: 52, weight: .heavy, design: .rounded))
                        .foregroundStyle(Self.ink)
                        .monospacedDigit()
                    Text("km")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Self.dim)
                }
                .padding(.top, 2)

                // 地图
                ZStack {
                    if let mapImage {
                        Image(uiImage: mapImage)
                            .resizable()
                            .scaledToFill()
                    } else {
                        LinearGradient(
                            colors: [Self.cardSurface2, Self.cardSurface],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        VStack(spacing: 6) {
                            Image(systemName: "map")
                                .font(.system(size: 24))
                                .foregroundStyle(Self.dim)
                            Text(trackText)
                                .font(.system(size: 11))
                                .foregroundStyle(Self.dim)
                        }
                    }
                }
                .frame(width: Self.mapWidth, height: Self.mapHeight)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                )
                .padding(.top, 12)

                // 图例
                HStack(spacing: 12) {
                    legendDot(color: .brand, text: "起点")
                    legendDot(color: .danger, text: "终点")
                    Spacer()
                    if session.autoCheckedIn {
                        Pill(text: "自动打卡")
                    }
                }
                .padding(.top, 8)

                // 指标
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)
                    ],
                    alignment: .leading,
                    spacing: 10
                ) {
                    metric("平均配速", paceText)
                    metric("步数", "\(session.steps)")
                    metric("平均步幅", String(format: "%.0f cm", session.avgStrideCm))
                    metric("平均步频", String(format: "%.0f", session.avgCadence))
                    metric("消耗", "\(Int(session.calories)) kcal")
                    metric("加练奖励", "+\(session.bonusEnergy)")
                }
                .padding(.top, 10)

                Spacer(minLength: 0)

                HStack {
                    Text("达标自动打卡 · 每一步都算数")
                        .font(.system(size: 10))
                        .foregroundStyle(Self.dim)
                    Spacer()
                    Text("STEPMARK")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Self.dim.opacity(0.7))
                        .kerning(1.5)
                }
            }
            .padding(22)
        }
        .frame(width: Self.cardWidth, height: Self.cardHeight)
        .clipped()
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(Self.dim)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Self.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func legendDot(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(text)
                .font(.system(size: 10))
                .foregroundStyle(Self.dim)
        }
    }
}

// MARK: - 分享界面

struct ShareCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    let session: WorkoutSession

    @State private var mapImage: UIImage?
    @State private var shareURL: URL?
    @State private var errorText: String?
    @State private var isRendering = true

    private let previewScale: CGFloat = 0.84

    var body: some View {
        NavigationStack {
            ZStack {
                Color.appBg.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        ShareCardView(session: session, mapImage: mapImage)
                            .scaleEffect(previewScale, anchor: .topLeading)
                            .frame(
                                width: ShareCardView.cardWidth * previewScale,
                                height: ShareCardView.cardHeight * previewScale,
                                alignment: .topLeading
                            )

                        if let errorText {
                            Text(errorText)
                                .font(.system(size: 12))
                                .foregroundStyle(Color.danger)
                                .multilineTextAlignment(.center)
                        }

                        if let shareURL {
                            ShareLink(item: shareURL) {
                                HStack(spacing: 8) {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.system(size: 14, weight: .bold))
                                    Text("分享这张图片")
                                }
                            }
                            .buttonStyle(PrimaryButtonStyle())
                        } else {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text(isRendering ? "正在生成分享图…" : "准备中…")
                            }
                            .font(.system(size: 13))
                            .foregroundStyle(Color.textMuted)
                            .frame(maxWidth: .infinity, minHeight: 52)
                        }

                        Text("分享图是 PNG 图片（1170×1680），对方可以直接保存或转发。")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.textMuted)
                            .multilineTextAlignment(.center)
                        if session.track == nil || (session.track?.count ?? 0) < 2 {
                            Text("本次记录没有轨迹，卡片中会用占位图替代地图。")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.warn)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(18)
                }
            }
            .navigationTitle("分享")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .task { await renderShare() }
    }

    @MainActor
    private func renderShare() async {
        isRendering = true
        errorText = nil
        let track = session.track ?? []
        let snapshot = await MapSnapshotRenderer.makeImage(
            track: track,
            size: CGSize(width: ShareCardView.mapWidth, height: ShareCardView.mapHeight)
        )
        mapImage = snapshot

        let renderer = ImageRenderer(content: ShareCardView(session: session, mapImage: snapshot))
        renderer.scale = 3
        guard let image = renderer.uiImage, let data = image.pngData() else {
            errorText = "生成分享图失败，请重试"
            isRendering = false
            return
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("StepMark-share-\(session.id.uuidString).png")
        do {
            try data.write(to: url, options: .atomic)
            shareURL = url
        } catch {
            errorText = "写入分享图失败：\(error.localizedDescription)"
        }
        isRendering = false
    }
}
