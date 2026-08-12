import SwiftData
import SwiftUI

@main
struct XOALAlgebraApp: App {
    private let modelContainer: ModelContainer

    init() {
        let schema = Schema(versionedSchema: XOALAlgebraSchemaV1.self)
        let configuration = ModelConfiguration(
            schema: schema,
            cloudKitDatabase: .none
        )

        do {
            modelContainer = try ModelContainer(
                for: schema,
                migrationPlan: XOALAlgebraMigrationPlan.self,
                configurations: [configuration]
            )
        } catch {
            fatalError("SwiftData 저장소를 만들 수 없습니다: \(error.localizedDescription)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.light)
                .tint(.deepIndigo)
        }
        .modelContainer(modelContainer)
    }
}
