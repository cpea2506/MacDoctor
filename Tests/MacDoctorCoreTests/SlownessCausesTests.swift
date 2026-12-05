import MacDoctorCore
import Testing

struct SlownessCausesTests {
    private func health(
        free: Double? = nil, pressure: MemoryPressure = .normal, thermal: ThermalLevel = .nominal,
        lowPower: Bool = false, top: [ProcessSample] = [], suggestion: String? = nil,
        restart: Bool = false
    ) -> HealthSnapshot {
        var snapshot = HealthSnapshot()
        snapshot.diskFreeFraction = free
        snapshot.pressure = pressure
        snapshot.thermal = thermal
        snapshot.lowPowerMode = lowPower
        snapshot.topCPU = top
        snapshot.suggestion = suggestion
        snapshot.restartSuggested = restart
        snapshot.uptimeSummary = restart ? "21 days since last restart" : nil

        return snapshot
    }

    private func process(_ name: String, cpu: Double = 0, rssMB: Int = 100) -> ProcessSample {
        ProcessSample(id: 1, cpu: cpu, rssKB: rssMB * 1024, name: name)
    }

    private func ids(_ inputs: SlownessInputs) -> [String] {
        SlownessCauses.rank(inputs).map(\.id)
    }

    @Test func aHealthyMacHasNoCauses() {
        #expect(SlownessCauses.rank(SlownessInputs(health: health(free: 0.5))).isEmpty)
    }

    @Test func aNearlyFullDiskIsTheFirstAndSurestCause() {
        let inputs = SlownessInputs(health: health(free: 0.04, pressure: .warning))
        let causes = SlownessCauses.rank(inputs)

        #expect(causes.first?.id == "disk-space")
        #expect(causes.first?.confidence == .high)
        #expect(causes.first?.target == .diskSpace)
    }

    @Test func aDiskThatIsGettingFullIsOnlyMediumConfidence() {
        let causes = SlownessCauses.rank(SlownessInputs(health: health(free: 0.12)))

        #expect(causes.map(\.confidence) == [.medium])
    }

    @Test func memoryPressureNamesTheAppToClose() {
        let critical = SlownessCauses.rank(
            SlownessInputs(health: health(pressure: .critical, suggestion: "Example Editor")))

        #expect(critical.first?.confidence == .high)
        #expect(critical.first?.detail.contains("Example Editor") == true)
        #expect(
            SlownessCauses.rank(SlownessInputs(health: health(pressure: .warning))).first?
                .confidence == .medium)
    }

    @Test func indexingIsReportedAsNormalNotAsABusyApp() {
        let inputs = SlownessInputs(health: health(top: [process("mds_stores", cpu: 90)]))
        let causes = SlownessCauses.rank(inputs)

        #expect(causes.map(\.id) == ["background-work"])
        #expect(causes.first?.confidence == .low)
    }

    @Test func aBusyAppIsFlaggedButNotWhenItIsOnlyModeratelyBusy() {
        #expect(
            ids(SlownessInputs(health: health(top: [process("Example Editor", cpu: 95)])))
                == ["busy-app"])
        #expect(
            ids(SlownessInputs(health: health(top: [process("Example Editor", cpu: 40)]))).isEmpty)
    }

    @Test func aHeavyLoginItemIsFlaggedAndALightOneIsNot() {
        let heavy = SlownessInputs(
            health: health(), loginItemLoad: [process("/Apps/Sync.app/sync", rssMB: 900)])
        let light = SlownessInputs(
            health: health(), loginItemLoad: [process("/Apps/Note.app/note", rssMB: 60)])

        #expect(ids(heavy) == ["login-item"])
        #expect(SlownessCauses.rank(heavy).first?.target == .startup)
        #expect(ids(light).isEmpty)
    }

    @Test func heatIsHighWhenSeriousAndLowWhenOnlyWarm() {
        #expect(
            SlownessCauses.rank(SlownessInputs(health: health(thermal: .serious))).first?
                .confidence == .high)
        #expect(
            SlownessCauses.rank(SlownessInputs(health: health(thermal: .fair))).first?
                .confidence == .low)
    }

    @Test func surerCausesComeFirstAndTiesKeepApplesOrder() {
        let inputs = SlownessInputs(
            health: health(
                free: 0.05, pressure: .warning, lowPower: true,
                top: [process("mds", cpu: 80)], restart: true))

        // Disk (high), then memory and low power (medium, in Apple's order), then the low ones.
        #expect(
            ids(inputs) == ["disk-space", "memory", "low-power", "background-work", "uptime"])
    }
}
