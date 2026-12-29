import Testing
import Foundation
@testable import ScreenCutCore

@Test func timeMapCutsMiddleAndScalesRate() {
    let slices = [
        SliceModel(id: "s1", sourceStartMs: 0, sourceEndMs: 2000, playbackRate: 1.0),
        SliceModel(id: "s2", sourceStartMs: 3000, sourceEndMs: 5000, playbackRate: 2.0)
    ]
    let tm = TimeMap(slices: slices)
    #expect(tm.totalOutputMs == 3000)
    #expect(tm.sourceMs(forOutputMs: 1000) == 1000)
    #expect(tm.sourceMs(forOutputMs: 2500) == 4000)

    let ranges = tm.outputRanges(forSourceStart: 1000, sourceEnd: 4000)
    #expect(ranges.count == 1)
    #expect(ranges[0] == OutputRange(outputStartMs: 1000, outputEndMs: 2500))
}

@Test func zoomScheduleSmoothTransitions() {
    let slices = [SliceModel(id: "s1", sourceStartMs: 0, sourceEndMs: 5000)]
    let tm = TimeMap(slices: slices)
    let mag = MagnificationModel(id: "z1", zoom: 2.0, targetNormalized: NormalizedPoint(x: 0.8, y: 0.2), sourceStartMs: 1000, sourceEndMs: 3000)
    let schedule = ZoomSchedule(magnifications: [mag], timeMap: tm)

    let before = schedule.sample(atOutputMs: 500)
    #expect(before.zoom == 1.0)

    let mid = schedule.sample(atOutputMs: 2000)
    #expect(mid.zoom == 2.0)
    #expect(abs(mid.centerX - 0.8) < 0.001)
    #expect(abs(mid.centerY - 0.2) < 0.001)
}

@Test func subtitleSRTFormatsCorrectly() {
    let slices = [SliceModel(id: "s1", sourceStartMs: 0, sourceEndMs: 4000)]
    let doc = SubtitleDocument(cues: [SubtitleCue(id: "c1", sourceStartMs: 500, sourceEndMs: 2500, text: "你好 ScreenCut")])
    let projected = SubtitleSRT.project(subtitles: doc, timeMap: TimeMap(slices: slices))
    let srt = SubtitleSRT.format(cues: projected)
    #expect(srt.contains("00:00:00,500 --> 00:00:02,500"))
    #expect(srt.contains("你好 ScreenCut"))
}

@Test func motionTrackClustersClicksIntoAutoZooms() {
    let track = MotionTrack(samples: [
        MotionSample(sourceMs: 1000, x: 0.2, y: 0.3, isClick: true),
        MotionSample(sourceMs: 1800, x: 0.3, y: 0.3, isClick: true),
        MotionSample(sourceMs: 6000, x: 0.8, y: 0.7, isClick: true)
    ])
    let zooms = track.generateAutoZooms(defaultZoom: 1.8, clusterGapMs: 1800, maxSourceMs: 10000)
    #expect(zooms.count == 2)
    #expect(zooms[0].zoom == 1.8)
    #expect(abs((zooms[0].targetNormalized?.x ?? 0) - 0.25) < 0.01)
    #expect(zooms[0].generated == true)
    #expect(zooms[1].sourceStartMs == 5750)
}

@Test func motionTrackSpringSmoothingMovesTowardTarget() {
    let track = MotionTrack(samples: [
        MotionSample(sourceMs: 0, x: 0.0, y: 0.0),
        MotionSample(sourceMs: 100, x: 1.0, y: 0.5)
    ])
    let mid = track.smoothedPosition(atSourceMs: 250)!
    #expect(mid.x > 0.2 && mid.x < 1.0)
    #expect(mid.y > 0.1 && mid.y < 0.5)
}
