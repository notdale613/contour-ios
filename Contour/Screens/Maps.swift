import MapKit
import SwiftUI

/// Everywhere you have been, on Apple's map.
struct MapsView: View {
    @EnvironmentObject private var log: Log
    @State private var kind = ""
    @State private var place = MapCameraPosition.automatic
    @State private var satellite = false
    @State private var lines: [Line] = []
    struct Line: Identifiable { let id: String; let path: [CLLocationCoordinate2D] }

    var body: some View {
        NavigationStack {
            Map(position: $place) {
                ForEach(lines) { l in MapPolyline(coordinates: l.path).stroke(Color.contour.opacity(0.75), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)) }
            }
            .mapStyle(satellite ? .hybrid(elevation: .realistic) : .standard(elevation: .realistic, pointsOfInterest: .excludingAll))
            .mapControls { MapCompass(); MapScaleView() }
            .navigationTitle("Maps").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { NavigationLink { WebPage(hash: "maps", title: "Routes", keep: true) } label: { Label("Routes", systemImage: "point.topleft.down.to.point.bottomright.curvepath.fill") } }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Map options", systemImage: "slider.horizontal.3") {
                        Picker("Show", selection: $kind) { Text("Everything").tag(""); Text("Runs").tag("run"); Text("Walks").tag("walk"); Text("Hikes").tag("hike"); Text("Rides").tag("ride") }
                        Toggle("Satellite", isOn: $satellite)
                        Button("Show all of it", systemImage: "arrow.up.left.and.arrow.down.right") { place = .automatic }
                    }
                }
            }
            .task(id: key) { lines = log.runs.filter { !$0.line.isEmpty && (kind.isEmpty || $0.kind == kind) }.prefix(300).map { Line(id: $0.id, path: $0.path) }.filter { $0.path.count > 1 } }
            .overlay { if log.loaded, lines.isEmpty { ContentUnavailableView("No routes yet", systemImage: "map", description: Text("Outdoor workouts from your watch appear here.")) } }
        }
    }
    private var key: String { kind + "\(log.runs.count)" + (log.runs.first?.id ?? "") }
}
