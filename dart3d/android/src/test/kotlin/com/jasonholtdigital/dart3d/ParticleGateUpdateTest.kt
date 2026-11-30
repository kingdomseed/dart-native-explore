package com.jasonholtdigital.dart3d

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class ParticleGateUpdateTest {

    private fun emitter(
        type: String = "particleEmitter",
        emitRate: Double = 20.0,
        paused: Boolean = false,
        enabled: Boolean = true,
    ): JSONObject = JSONObject()
        .put("type", type)
        .put(
            "properties",
            JSONObject()
                .put("emitRate", JSONObject().put("d", emitRate))
                .put("paused", JSONObject().put("b", paused))
                .put("enabled", JSONObject().put("b", enabled)),
        )

    @Test
    fun pausedOnlyToggleIsRecognizedAsGateOnly() {
        val prev = listOf(emitter(paused = false, enabled = true))
        val next = listOf(emitter(paused = true, enabled = true))
        val gates = isParticleGateOnlyUpdate(prev, next)
        assertNotNull(gates)
        assertEquals(listOf(true to true), gates)
    }

    @Test
    fun enabledOnlyToggleIsRecognizedAsGateOnly() {
        val prev = listOf(emitter(type = "meshParticleEmitter", paused = false, enabled = true))
        val next = listOf(emitter(type = "meshParticleEmitter", paused = false, enabled = false))
        val gates = isParticleGateOnlyUpdate(prev, next)
        assertNotNull(gates)
        assertEquals(listOf(false to false), gates)
    }

    @Test
    fun structuralEmitterChangeFallsBackToRebuild() {
        val prev = listOf(emitter(emitRate = 20.0, paused = false))
        val next = listOf(emitter(emitRate = 40.0, paused = true))
        assertNull(isParticleGateOnlyUpdate(prev, next))
    }

    @Test
    fun nonParticleComponentChangeFallsBackToRebuild() {
        val meshA = JSONObject().put("type", "mesh").put("properties", JSONObject().put("a", 1))
        val meshB = JSONObject().put("type", "mesh").put("properties", JSONObject().put("a", 2))
        val prev = listOf(meshA, emitter(paused = false))
        val next = listOf(meshB, emitter(paused = true))
        assertNull(isParticleGateOnlyUpdate(prev, next))
    }
}
