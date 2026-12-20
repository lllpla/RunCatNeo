import Foundation
import Testing

@testable import Model

struct CustomMetricsCardLayoutCacheTests {
    @Test
    func first_layout_is_recorded_for_each_source_id() {
        let cache = CustomMetricsCardLayoutCache()
        cache.recordSize(CGSize(width: 200, height: 180), for: UUID(1))
        cache.recordSize(CGSize(width: 220, height: 200), for: UUID(2))
        #expect(cache.size(for: UUID(1)) == CGSize(width: 200, height: 180))
        #expect(cache.size(for: UUID(2)) == CGSize(width: 220, height: 200))
        #expect(cache.size(for: UUID(3)) == nil)
    }

    @Test
    func only_latest_size_is_kept_per_source_id() {
        let cache = CustomMetricsCardLayoutCache()
        let id = UUID(1)
        cache.recordSize(CGSize(width: 200, height: 180), for: id)
        cache.recordSize(CGSize(width: 250, height: 220), for: id)
        #expect(cache.size(for: id) == CGSize(width: 250, height: 220))
    }

    @Test
    func resolved_height_falls_back_to_the_minimum_before_any_measurement() {
        let cache = CustomMetricsCardLayoutCache()
        #expect(cache.resolvedHeight(minimum: 158, for: UUID(1)) == 158)
    }

    @Test
    func resolved_height_prefers_the_taller_measured_height() {
        let cache = CustomMetricsCardLayoutCache()
        let id = UUID(1)
        cache.recordSize(CGSize(width: 200, height: 210), for: id)
        #expect(cache.resolvedHeight(minimum: 158, for: id) == 210)
    }

    @Test
    func resolved_height_never_drops_below_the_minimum() {
        let cache = CustomMetricsCardLayoutCache()
        let id = UUID(1)
        cache.recordSize(CGSize(width: 200, height: 90), for: id)
        #expect(cache.resolvedHeight(minimum: 158, for: id) == 158)
    }
}
