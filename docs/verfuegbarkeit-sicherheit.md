# Verfügbarkeit & Sicherheit

| Setting | Wert | Begründung |
|---|---|---|
| `strategy` | `RollingUpdate`, `maxUnavailable: 0`, `maxSurge: 1` | Explizit statt Default (25 %, rundet bei 2 Replicas ungünstig). Während des Rollouts fehlt kein Pod, es läuft kurz ein dritter. |
| `startupProbe` | 30 × 2 s auf `/actuator/health/readiness` | 60 s Startbudget, ohne dass die Liveness-Probe den Pod beim Start beendet. `timeoutSeconds: 5`, weil auf 1 Core eine GC-Pause den Actuator-Call über 1 s ziehen kann. |
| Probes auf Port 8081 | `management` | Der Management-Port ist im Service nicht freigegeben, über Istio also nicht erreichbar, nur direkt an der Pod-IP. |
| `automountServiceAccountToken` | `false` | Die App braucht die Kubernetes-API nicht. Ohne Token im Pod gibt es nach einem Container-Escape keinen Token zum Missbrauchen. |
| `securityContext` | `runAsNonRoot`, `runAsUser: 185`, `readOnlyRootFilesystem`, `capabilities.drop: ["ALL"]`, `allowPrivilegeEscalation: false`, `seccompProfile: RuntimeDefault` | Grundhärtung. UID 185 passt zum UBI-Image. |
| `/tmp` als `emptyDir` mit `sizeLimit: 64Mi` | | Wegen `readOnlyRootFilesystem` das einzige beschreibbare Verzeichnis (Tomcat-Work-Dir, Attach-Socket für `jcmd`). Läuft es voll, wird nur dieser Pod evicted. |
| `podAntiAffinity` | `preferred`, `topologyKey: kubernetes.io/hostname` | Verteilt die Replicas auf verschiedene Nodes. Die PDB schützt nur vor geplantem Draining, nicht vor einem Node-Ausfall. `preferred`, damit Scheduling in kleinen Clustern nicht blockiert. |
| PDB `minAvailable: 1` | | Bei Node-Drain bleibt immer ein Pod verfügbar. |
| PDB `unhealthyPodEvictionPolicy` | `AlwaysAllow` | GA seit Kubernetes 1.31. Pods, die nicht Ready sind (z. B. CrashLoopBackOff), dürfen immer evicted werden. Mit dem Default blockiert ein kaputter Pod jeden Node-Drain. |
| Labels `app.kubernetes.io/*`, `helm.sh/chart` | nur Helm-Charts | Standard-Labels für Tools und Istio (`canonical-revision`). Nur in `labels`, der Selector bleibt `app`, weil `spec.selector` unveränderlich ist und eine Änderung jedes `helm upgrade` scheitern ließe. |

Zurück zur [Übersicht](../readme.md).
