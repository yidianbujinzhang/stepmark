import SwiftUI
import MapKit
import CoreLocation

// MARK: - 地图（起点 / 终点 / 轨迹线）

struct TrackMapView: UIViewRepresentable {
    var track: [TrackPoint]

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.delegate = context.coordinator
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.showsCompass = false
        map.showsScale = false
        map.showsUserLocation = false
        map.pointOfInterestFilter = .excludingAll
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.update(map: map, track: track)
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        private var lastCount = -1
        private var lastFirstLat: Double?
        private var lastLastLat: Double?
        private var lastLastLon: Double?

        func update(map: MKMapView, track: [TrackPoint]) {
            let firstLat = track.first?.lat
            let lastLat = track.last?.lat
            let lastLon = track.last?.lon
            if track.count == lastCount,
               firstLat == lastFirstLat,
               lastLat == lastLastLat,
               lastLon == lastLastLon {
                return
            }
            lastCount = track.count
            lastFirstLat = firstLat
            lastLastLat = lastLat
            lastLastLon = lastLon

            map.removeOverlays(map.overlays)
            map.removeAnnotations(map.annotations)

            guard !track.isEmpty else { return }
            let coords = track.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }

            let start = MKPointAnnotation()
            start.coordinate = coords[0]
            start.title = "start"
            map.addAnnotation(start)

            if coords.count >= 2 {
                let end = MKPointAnnotation()
                end.coordinate = coords[coords.count - 1]
                end.title = "end"
                map.addAnnotation(end)

                let line = MKPolyline(coordinates: coords, count: coords.count)
                map.addOverlay(line)
            }

            let region = MapSnapshotRenderer.region(for: coords)
            map.setRegion(region, animated: false)
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let line = overlay as? MKPolyline {
                let renderer = MKPolylineRenderer(polyline: line)
                renderer.strokeColor = UIColor(red: 0.235, green: 0.890, blue: 0.545, alpha: 1)
                renderer.lineWidth = 4
                renderer.lineCap = .round
                renderer.lineJoin = .round
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let point = annotation as? MKPointAnnotation else { return nil }
            let id = "stepmark.pin"
            var view = mapView.dequeueReusableAnnotationView(withIdentifier: id) as? MKMarkerAnnotationView
            if view == nil {
                view = MKMarkerAnnotationView(annotation: point, reuseIdentifier: id)
                view?.canShowCallout = false
                view?.displayPriority = .required
                view?.titleVisibility = .hidden
                view?.subtitleVisibility = .hidden
            } else {
                view?.annotation = point
            }
            let isStart = point.title == "start"
            view?.glyphText = isStart ? "起" : "终"
            view?.markerTintColor = isStart
                ? UIColor(red: 0.235, green: 0.890, blue: 0.545, alpha: 1)
                : UIColor(red: 1.0, green: 0.361, blue: 0.478, alpha: 1)
            return view
        }
    }
}

// MARK: - 地图卡片（带空状态）

struct TrackMapCard: View {
    var track: [TrackPoint]?
    var height: CGFloat = 190
    var placeholderText: String = "本次没有轨迹数据"

    var body: some View {
        ZStack {
            if let track, !track.isEmpty {
                TrackMapView(track: track)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.surface2)
                VStack(spacing: 6) {
                    Image(systemName: "map")
                        .font(.system(size: 22))
                        .foregroundStyle(Color.textMuted)
                    Text(placeholderText)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textMuted)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.hairline, lineWidth: 1)
        )
    }
}

// MARK: - 轨迹缩略图（记录列表用，离线 Canvas 绘制）

struct TrackThumbnailView: View {
    var track: [TrackPoint]?
    var size: CGFloat = 52

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.surface2)

            if let track, track.count >= 2 {
                Canvas { context, canvasSize in
                    // 地图感网格
                    var grid = Path()
                    let step = canvasSize.width / 4
                    for i in 1..<4 {
                        let value = step * CGFloat(i)
                        grid.move(to: CGPoint(x: value, y: 0))
                        grid.addLine(to: CGPoint(x: value, y: canvasSize.height))
                        grid.move(to: CGPoint(x: 0, y: value))
                        grid.addLine(to: CGPoint(x: canvasSize.width, y: value))
                    }
                    context.stroke(grid, with: .color(Color.primary.opacity(0.06)), lineWidth: 1)

                    var minLat = track[0].lat
                    var maxLat = track[0].lat
                    var minLon = track[0].lon
                    var maxLon = track[0].lon
                    for p in track {
                        minLat = min(minLat, p.lat)
                        maxLat = max(maxLat, p.lat)
                        minLon = min(minLon, p.lon)
                        maxLon = max(maxLon, p.lon)
                    }
                    let pad: CGFloat = 7
                    let w = canvasSize.width - pad * 2
                    let h = canvasSize.height - pad * 2
                    let latSpan = max(maxLat - minLat, 0.00001)
                    let lonSpan = max(maxLon - minLon, 0.00001)

                    var points: [CGPoint] = []
                    points.reserveCapacity(track.count)
                    for p in track {
                        let x = pad + CGFloat((p.lon - minLon) / lonSpan) * w
                        let y = pad + CGFloat(1 - (p.lat - minLat) / latSpan) * h
                        points.append(CGPoint(x: x, y: y))
                    }

                    if let first = points.first, let last = points.last {
                        var path = Path()
                        path.move(to: first)
                        for pt in points.dropFirst() {
                            path.addLine(to: pt)
                        }
                        context.stroke(
                            path,
                            with: .color(.brand),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                        )
                        context.fill(
                            Path(ellipseIn: CGRect(x: first.x - 3, y: first.y - 3, width: 6, height: 6)),
                            with: .color(.brand)
                        )
                        context.fill(
                            Path(ellipseIn: CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6)),
                            with: .color(.danger)
                        )
                    }
                }
            } else {
                Image(systemName: "figure.run")
                    .font(.system(size: 16))
                    .foregroundStyle(Color.textMuted.opacity(0.6))
            }
        }
        .frame(width: size, height: size)
    }
}
