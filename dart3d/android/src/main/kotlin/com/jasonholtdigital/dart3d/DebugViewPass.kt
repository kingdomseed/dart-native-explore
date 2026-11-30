package com.jasonholtdigital.dart3d

import android.util.Log
import com.google.android.filament.Engine
import com.google.android.filament.Material
import com.google.android.filament.MaterialInstance

internal class DebugViewPass(
    private val engine: Engine,
    private val loadMaterial: (MaterialPackages.Spec) -> Material,
) {
    private var materialBacking: Material? = null
    private var instance: MaterialInstance? = null
    private val savedMaterials = HashMap<Pair<Int, Int>, MaterialInstance>()

    var mode: String = "none"
        private set

    private fun ensureInstance(): MaterialInstance? {
        instance?.let { return it }
        return try {
            val mat = materialBacking ?: loadMaterial(
                MaterialPackages.debugViewSpec(MaterialPackages.apiFor(engine.backend))
            ).also { materialBacking = it }
            mat.createInstance().also { instance = it }
        } catch (t: Throwable) {
            Log.w(TAG, "debugView material unavailable", t)
            null
        }
    }

    fun apply(mode: String, nodes: Collection<FsceneRealizer.NodeRec>) {
        this.mode = mode
        val rm = engine.renderableManager
        if (mode == "none") {
            for ((slot, orig) in savedMaterials) {
                val (entity, prim) = slot
                if (rm.hasComponent(entity)) {
                    rm.setMaterialInstanceAt(rm.getInstance(entity), prim, orig)
                }
            }
            savedMaterials.clear()
            return
        }
        val modeNum = when (mode) {
            "normals" -> 1f
            "uv" -> 2f
            "depth" -> 3f
            "wireframe" -> 4f
            else -> {
                apply("none", nodes)
                return
            }
        }
        val dbgInst = ensureInstance() ?: return
        dbgInst.setParameter("debugMode", modeNum)
        fun applyEntity(entity: Int) {
            if (!rm.hasComponent(entity)) return
            val ri = rm.getInstance(entity)
            val primCount = rm.getPrimitiveCount(ri)
            for (prim in 0 until primCount) {
                val key = entity to prim
                if (key !in savedMaterials) {
                    savedMaterials[key] = rm.getMaterialInstanceAt(ri, prim)
                }
                rm.setMaterialInstanceAt(ri, prim, dbgInst)
            }
        }
        for (rec in nodes) {
            applyEntity(rec.entity)
            for (ie in rec.instanceEntities) applyEntity(ie)
        }
    }

    fun clearSaved() {
        savedMaterials.clear()
    }

    fun reapplyIfActive(nodes: Collection<FsceneRealizer.NodeRec>) {
        if (mode != "none") apply(mode, nodes)
    }

    fun destroy() {
        instance?.let { engine.destroyMaterialInstance(it) }
        materialBacking?.let { engine.destroyMaterial(it) }
        instance = null
        materialBacking = null
        savedMaterials.clear()
    }

    companion object {
        private const val TAG = "dart3d"
    }
}
