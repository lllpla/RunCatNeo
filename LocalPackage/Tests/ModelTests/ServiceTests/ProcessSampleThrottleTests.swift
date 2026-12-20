import Foundation
import Testing

@testable import Model

struct ProcessSampleThrottleTests {
    private let ticksPerSecond = 1_000_000_000.0

    @Test
    func first_sample_is_always_allowed() {
        var sut = ProcessSampleThrottle(minimumInterval: 2, ticksPerSecond: ticksPerSecond)
        let isAllowed = sut.shouldSample(at: 1_000_000_000)
        #expect(isAllowed)
    }

    @Test
    func second_sample_inside_the_interval_is_skipped() {
        var sut = ProcessSampleThrottle(minimumInterval: 2, ticksPerSecond: ticksPerSecond)
        _ = sut.shouldSample(at: 1_000_000_000)
        let isAllowed = sut.shouldSample(at: 2_500_000_000)
        #expect(!isAllowed)
    }

    @Test
    func sample_is_allowed_once_the_interval_has_elapsed() {
        var sut = ProcessSampleThrottle(minimumInterval: 2, ticksPerSecond: ticksPerSecond)
        _ = sut.shouldSample(at: 1_000_000_000)
        let isAllowed = sut.shouldSample(at: 3_000_000_000)
        #expect(isAllowed)
    }

    @Test
    func interval_is_measured_from_the_last_accepted_sample() {
        var sut = ProcessSampleThrottle(minimumInterval: 2, ticksPerSecond: ticksPerSecond)
        _ = sut.shouldSample(at: 1_000_000_000)
        _ = sut.shouldSample(at: 2_000_000_000)
        _ = sut.shouldSample(at: 2_500_000_000)
        let isAllowed = sut.shouldSample(at: 3_000_000_000)
        #expect(isAllowed)
    }

    @Test
    func a_clock_that_moves_backwards_is_treated_as_elapsed() {
        var sut = ProcessSampleThrottle(minimumInterval: 2, ticksPerSecond: ticksPerSecond)
        _ = sut.shouldSample(at: 5_000_000_000)
        let isAllowed = sut.shouldSample(at: 1_000_000_000)
        #expect(isAllowed)
    }

    @Test
    func macos_default_interval_matches_a_real_timebase() {
        var sut = ProcessSampleThrottle(minimumInterval: 1)
        let firstAllowed = sut.shouldSample(at: mach_absolute_time())
        let secondAllowed = sut.shouldSample(at: mach_absolute_time())
        #expect(firstAllowed)
        #expect(!secondAllowed)
    }
}
