import Testing

@testable import Model

struct NetworkUsageSamplerTests {
    @Test
    func snapshot_usesSecondSampleAndRanksDownloadAndUploadIndependently() throws {
        let output = """
            ,bytes_in,bytes_out,
            Alpha,10,20,
            Beta,30,40,
            Alpha,5,6,
            Beta,7,8,
            ,bytes_in,bytes_out,
            Alpha.101,4,9,
            Beta.102,13,2,
            Gamma.103,11,22,
            Delta.104,2,17,
            Epsilon.105,8,6,
            Zeta.106,1,1,
            """

        let snapshot = try NetworkUsageSampler.snapshot(from: output) { _, name in (name, name) }

        #expect(snapshot.download.map(\.name) == ["Beta", "Gamma", "Epsilon", "Alpha", "Delta"])
        #expect(snapshot.download.map(\.bytesPerSecond) == [13, 11, 8, 4, 2])
        #expect(snapshot.upload.map(\.name) == ["Gamma", "Delta", "Alpha", "Epsilon", "Beta"])
        #expect(snapshot.upload.map(\.bytesPerSecond) == [22, 17, 9, 6, 2])
    }

    @Test
    func snapshot_aggregatesHelperProcessesByApplicationAndOmitsZeroTraffic() throws {
        let output = """
            ,bytes_in,bytes_out,
            ,bytes_in,bytes_out,
            MyApp Helper,1,1,
            MyApp Helper.201,30,10,
            MyApp Helper (Renderer).202,40,20,
            Idle.203,0,0,
            """

        let snapshot = try NetworkUsageSampler.snapshot(from: output) { pid, name in
            pid == 201 || pid == 202 ? ("MyApp", "MyApp") : (name, name)
        }

        #expect(snapshot.download.map(\.bytesPerSecond) == [70])
        #expect(snapshot.upload.map(\.bytesPerSecond) == [30])
    }

    @Test
    func snapshot_rejectsOutputWithoutTwoSamples() {
        #expect(throws: (any Error).self) {
            try NetworkUsageSampler.snapshot(from: ",bytes_in,bytes_out,\nProcess.1,1,2\n")
        }
    }

    @Test
    func streamingSkipsCumulativeCountersAndSeparatesDeltaBlocks() throws {
        var parser = NetworkUsageSampler.StreamParser()
        let header = ",bytes_in,bytes_out,"
        let lines = [header, "A.0,900,800,", header, "A.0,9,5,", header, "A.0,4,6,", header, header]
        let results = try lines.compactMap { try parser.consume($0) }
        #expect(results.count == 3)
        #expect(results.flatMap(\.download).map(\.bytesPerSecond) == [9, 4])
        #expect(results.flatMap(\.upload).map(\.bytesPerSecond) == [5, 6])
        #expect(results.last?.download.isEmpty == true)
    }

    @Test
    func boundedBatchFlushesLastBlockAtEOF() throws {
        var parser = NetworkUsageSampler.StreamParser()
        for line in [",bytes_in,bytes_out,", "A.0,42,0,", ",bytes_in,bytes_out,", "A.0,8,0,"] {
            _ = try parser.consume(line)
        }
        let result = try parser.finishBatch()
        #expect(result?.download.first?.bytesPerSecond == 8)
    }
}
