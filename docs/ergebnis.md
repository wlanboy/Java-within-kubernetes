# Ergebnis in Zahlen

Gemessen im kind-Cluster mit Istio-Sidecar (`chart/`, 1 CPU, 130k Requests mit ~4300 req/s),
verglichen mit dem Stand vor den Optimierungen (eclipse-temurin, `JarLauncher`, kein AOT-Cache,
`MaxRAMPercentage=70`, Tomcat mit WebSocket und EL).

| | vorher | jetzt |
|---|---|---|
| Startzeit (`Started HelloworldApplication in ...`) | 1,7–1,9 s | 0,79 s (Docker, 1 CPU: 0,72–0,84 s) |
| Heap | 358 MB (70 % von 512Mi, voll committed) | `-Xms64m -Xmx128m`, ~30 MB belegt |
| NMT committed | 440 MB | 146 MB |
| RSS unter Last (`memory.peak`) | ~200 MiB | 111–127 MiB |
| requests / limits | 250m/256Mi, 1/512Mi | 100m/160Mi, 1/320Mi |

Den größten Anteil an der Startzeit hat der JDK-AOT-Cache, den größten Anteil am Speicher der
feste Heap. Tomcat ohne WebSocket/EL bringt nur wenige MB.

Zurück zur [Übersicht](../readme.md).
