package com.jasonholtdigital.dart3d

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * JVM unit tests for Milestone 5A `flutter_scene 0.25` wire & rendering parity:
 * - All 6 `CameraSpec` orthographic sizing modes + zoom + offset + negative near + legacy alias
 * - `StageEffects.TemporalAntiAliasing` 0.25 defaults and `Smaa.decode`
 * - `FsceneRealizer.filamentRenderPriority` mapping
 */
class Parity025Test {

    private fun tagStr(v: String) = JSONObject().put("s", v)
    private fun tagNum(v: Double) = JSONObject().put("d", v)
    private fun tagVec2(x: Double, y: Double) =
        JSONObject().put("v2", JSONArray().put(x).put(y))

    @Test
    fun orthoHeightWidthContainCoverStretchPixelsPerUnit() {
        // height mode (aspect 2.0, height 10 -> halfH=5, halfW=10)
        val heightSpec = RenderTargets.CameraSpec.parse(
            JSONObject()
                .put("projection", tagStr("orthographic"))
                .put("orthographicSize", tagStr("height"))
                .put("orthographicHeight", tagNum(10.0))
                .put("orthographicNear", tagNum(-20.0))
                .put("orthographicFar", tagNum(200.0))
        )
        val hb = heightSpec.computeOrthoBounds(aspect = 2.0)
        assertEquals(-10.0, hb[0], 1e-6)
        assertEquals(10.0, hb[1], 1e-6)
        assertEquals(-5.0, hb[2], 1e-6)
        assertEquals(5.0, hb[3], 1e-6)
        assertEquals(-20.0, hb[4], 1e-6)
        assertEquals(200.0, hb[5], 1e-6)

        // width mode (aspect 2.0, width 12, zoom 2 -> halfW=3, halfH=1.5)
        val widthSpec = RenderTargets.CameraSpec.parse(
            JSONObject()
                .put("projection", tagStr("orthographic"))
                .put("orthographicSize", tagStr("width"))
                .put("orthographicWidth", tagNum(12.0))
                .put("orthographicZoom", tagNum(2.0))
                .put("orthographicOffset", tagVec2(1.5, -0.5))
        )
        val wb = widthSpec.computeOrthoBounds(aspect = 2.0)
        assertEquals(-1.5, wb[0], 1e-6) // -3 + 1.5
        assertEquals(4.5, wb[1], 1e-6)  // +3 + 1.5
        assertEquals(-2.0, wb[2], 1e-6) // -1.5 - 0.5
        assertEquals(1.0, wb[3], 1e-6)  // +1.5 - 0.5

        // contain mode (ref 8x8 = 1.0; aspect 2.0 wider -> fits height 8 -> halfH=4, halfW=8)
        val containSpec = RenderTargets.CameraSpec.parse(
            JSONObject()
                .put("projection", tagStr("orthographic"))
                .put("orthographicSize", tagStr("contain"))
                .put("orthographicWidth", tagNum(8.0))
                .put("orthographicHeight", tagNum(8.0))
        )
        val cb = containSpec.computeOrthoBounds(aspect = 2.0)
        assertEquals(-8.0, cb[0], 1e-6)
        assertEquals(8.0, cb[1], 1e-6)
        assertEquals(-4.0, cb[2], 1e-6)
        assertEquals(4.0, cb[3], 1e-6)

        // cover mode (ref 8x8 = 1.0; aspect 2.0 wider -> fits width 8 -> halfW=4, halfH=2)
        val coverSpec = RenderTargets.CameraSpec.parse(
            JSONObject()
                .put("projection", tagStr("orthographic"))
                .put("orthographicSize", tagStr("cover"))
                .put("orthographicWidth", tagNum(8.0))
                .put("orthographicHeight", tagNum(8.0))
        )
        val vb = coverSpec.computeOrthoBounds(aspect = 2.0)
        assertEquals(-4.0, vb[0], 1e-6)
        assertEquals(4.0, vb[1], 1e-6)
        assertEquals(-2.0, vb[2], 1e-6)
        assertEquals(2.0, vb[3], 1e-6)

        // stretch mode (exact 10x6 regardless of aspect)
        val stretchSpec = RenderTargets.CameraSpec.parse(
            JSONObject()
                .put("projection", tagStr("orthographic"))
                .put("orthographicSize", tagStr("stretch"))
                .put("orthographicWidth", tagNum(10.0))
                .put("orthographicHeight", tagNum(6.0))
        )
        val sb = stretchSpec.computeOrthoBounds(aspect = 2.0)
        assertEquals(-5.0, sb[0], 1e-6)
        assertEquals(5.0, sb[1], 1e-6)
        assertEquals(-3.0, sb[2], 1e-6)
        assertEquals(3.0, sb[3], 1e-6)

        // pixelsPerUnit mode (800x400 px at density 2.0 -> 400x200 logical dp / 50 ppu = 8x4 u -> half 4x2)
        val ppuSpec = RenderTargets.CameraSpec.parse(
            JSONObject()
                .put("projection", tagStr("orthographic"))
                .put("orthographicSize", tagStr("pixelsPerUnit"))
                .put("orthographicPixelsPerUnit", tagNum(50.0))
        )
        val pb = ppuSpec.computeOrthoBounds(
            aspect = 2.0,
            viewportW = 800,
            viewportH = 400,
            density = 2f,
        )
        assertEquals(-4.0, pb[0], 1e-6)
        assertEquals(4.0, pb[1], 1e-6)
        assertEquals(-2.0, pb[2], 1e-6)
        assertEquals(2.0, pb[3], 1e-6)
    }

    @Test
    fun legacyOrthoScaleAliasStillWorks() {
        val legacy = RenderTargets.CameraSpec.parse(
            JSONObject()
                .put("projection", tagStr("orthographic"))
                .put("orthoScale", tagNum(3.5))
                .put("near", tagNum(0.1))
                .put("far", tagNum(500.0))
        )
        assertTrue(legacy.usesLegacyOrthoScale)
        val b = legacy.computeOrthoBounds(aspect = 2.0)
        assertEquals(-7.0, b[0], 1e-6)
        assertEquals(7.0, b[1], 1e-6)
        assertEquals(-3.5, b[2], 1e-6)
        assertEquals(3.5, b[3], 1e-6)
        assertEquals(0.1, b[4], 1e-6)
        assertEquals(500.0, b[5], 1e-6)
    }

    @Test
    fun taa025DefaultsAndSmaaDecode() {
        val fx = StageEffects.decode(JSONObject())!!
        assertEquals(0.15, fx.temporalAntiAliasing.minimumCurrentWeight, 1e-9)
        assertEquals(1.2, fx.temporalAntiAliasing.varianceGamma, 1e-9)
        assertEquals(0.15, fx.temporalAntiAliasing.sharpness, 1e-9)
        assertEquals(11, fx.temporalAntiAliasing.jitterSequenceLength)
        assertEquals(0.46, fx.temporalAntiAliasing.jitterScale, 1e-9)
        assertFalse(fx.temporalAntiAliasing.objectMotion)
        assertFalse(fx.temporalAntiAliasing.skinnedMotion)

        val smaaFx = StageEffects.decode(
            JSONObject().put(
                "smaa",
                JSONObject()
                    .put("enabled", true)
                    .put("threshold", 0.08)
                    .put("maxSearchSteps", 24)
                    .put("cornerRounding", 30)
            )
        )!!
        assertTrue(smaaFx.smaa.enabled)
        assertEquals(0.08, smaaFx.smaa.threshold, 1e-9)
        assertEquals(24, smaaFx.smaa.maxSearchSteps)
        assertEquals(30, smaaFx.smaa.cornerRounding)
    }

    @Test
    fun filamentRenderPriorityClampsToThreeBitRange() {
        assertEquals(0, FsceneRealizer.filamentRenderPriority(-10.0))
        assertEquals(2, FsceneRealizer.filamentRenderPriority(-2.0))
        assertEquals(4, FsceneRealizer.filamentRenderPriority(0.0))
        assertEquals(6, FsceneRealizer.filamentRenderPriority(2.0))
        assertEquals(7, FsceneRealizer.filamentRenderPriority(10.0))
    }
}
