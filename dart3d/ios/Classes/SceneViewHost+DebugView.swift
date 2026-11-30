import SceneKit

extension SceneViewHost {
    func applySetDebugView(_ json: [String: Any]) {
        let mode = (json["mode"] as? String) ?? "none"
        debugViewMode = mode
        if mode == "none" {
            debugOptions = []
            restoreDebugModifiers()
            return
        }
        if mode == "wireframe" {
            restoreDebugModifiers()
            debugOptions = [.showWireframe]
            return
        }
        debugOptions = []
        let frag: String
        switch mode {
        case "normals":
            frag = "_output.color = float4(normalize(_surface.normal) * 0.5 + 0.5, 1.0);"
        case "uv":
            frag = "_output.color = float4(fract(_surface.diffuseTexcoord), 0.0, 1.0);"
        case "depth":
            frag = "float d = clamp(1.0 - length(_surface.position) / 25.0, 0.0, 1.0); _output.color = float4(d, d, d, 1.0);"
        default:
            restoreDebugModifiers()
            return
        }
        guard let root = scene?.rootNode else { return }
        root.enumerateHierarchy { node, _ in
            guard let mats = node.geometry?.materials else { return }
            for m in mats {
                let id = ObjectIdentifier(m)
                if self.savedDebugModifiers[id] == nil {
                    self.savedDebugModifiers[id] = (m, m.shaderModifiers)
                }
                var mods = self.savedDebugModifiers[id]?.1 ?? [:]
                mods[.fragment] = frag
                m.shaderModifiers = mods
            }
        }
    }

    func restoreDebugModifiers() {
        for (_, entry) in savedDebugModifiers {
            entry.0.shaderModifiers = entry.1
        }
        savedDebugModifiers.removeAll()
    }

    static func particleGateOnlyUpdates(
        prev: [[String: Any]],
        next: [[String: Any]]
    ) -> [(paused: Bool, enabled: Bool)]? {
        guard !prev.isEmpty, prev.count == next.count else { return nil }
        var gates: [(paused: Bool, enabled: Bool)] = []
        for i in 0..<prev.count {
            let a = prev[i]
            let b = next[i]
            guard let typeA = a["type"] as? String,
                  let typeB = b["type"] as? String,
                  typeA == typeB else { return nil }
            let propsA = a["properties"] as? [String: Any] ?? [:]
            let propsB = b["properties"] as? [String: Any] ?? [:]
            if typeA == "particleEmitter" || typeA == "meshParticleEmitter" {
                var strippedA = propsA
                var strippedB = propsB
                strippedA.removeValue(forKey: "paused")
                strippedA.removeValue(forKey: "enabled")
                strippedB.removeValue(forKey: "paused")
                strippedB.removeValue(forKey: "enabled")
                guard NSDictionary(dictionary: strippedA).isEqual(to: strippedB) else {
                    return nil
                }
                let paused = ((propsB["paused"] as? [String: Any])?["b"] as? Bool)
                    ?? (propsB["paused"] as? Bool) ?? false
                let enabled = ((propsB["enabled"] as? [String: Any])?["b"] as? Bool)
                    ?? (propsB["enabled"] as? Bool) ?? true
                gates.append((paused: paused, enabled: enabled))
            } else {
                guard NSDictionary(dictionary: propsA).isEqual(to: propsB) else {
                    return nil
                }
            }
        }
        return gates.isEmpty ? nil : gates
    }
}
