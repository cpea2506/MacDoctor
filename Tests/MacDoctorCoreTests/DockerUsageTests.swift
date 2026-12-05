import MacDoctorCore
import Testing

struct DockerUsageTests {
    @Test func readsDecimalSizes() {
        #expect(DockerUsage.bytes(fromSize: "1.5GB") == 1_500_000_000)
        #expect(DockerUsage.bytes(fromSize: "512MB") == 512_000_000)
        #expect(DockerUsage.bytes(fromSize: "45.6kB") == 45_600)
        #expect(DockerUsage.bytes(fromSize: "0B") == 0)
        #expect(DockerUsage.bytes(fromSize: "2.7GB (45%)") == 2_700_000_000)
        #expect(DockerUsage.bytes(fromSize: "lots") == nil)
        #expect(DockerUsage.bytes(fromSize: "") == nil)
    }

    @Test func addsUpOneSizePerLine() {
        #expect(DockerUsage.totalBytes(fromSizes: "1GB\n500MB\nnot a size\n") == 1_500_000_000)
        #expect(DockerUsage.totalBytes(fromSizes: "") == 0)
    }

    @Test func findsTheBuildCacheInSystemDF() {
        let text = """
            {"Active":"2","Reclaimable":"1GB (40%)","Size":"2.5GB","TotalCount":"5","Type":"Images"}
            {"Active":"0","Reclaimable":"3.2GB","Size":"3.2GB","TotalCount":"40","Type":"Build Cache"}
            """
        #expect(DockerUsage.buildCacheBytes(fromSystemDF: text) == 3_200_000_000)
        #expect(
            DockerUsage.buildCacheBytes(fromSystemDF: "Cannot connect to the Docker daemon") == 0)
    }
}
