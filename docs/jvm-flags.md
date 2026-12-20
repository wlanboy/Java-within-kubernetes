# JVM-Flags (`JAVA_TOOL_OPTIONS`)

Gesetzt in `javaOpts` (Helm) bzw. `JAVA_TOOL_OPTIONS` in [manifests/deployment.yaml](../manifests/deployment.yaml).

| Flag | Begründung |
|---|---|
| `-Xms64m` / `-Xmx128m` | Fester Heap nach Messung: ~30 MB belegt nach 170k Requests. `MaxRAMPercentage`/`InitialRAMPercentage` dimensionieren nach dem Container-Limit (bei 512Mi und 70 % waren das 358 MB für ~30 MB Live-Daten), ohne Limit sogar nach dem Host-RAM. Bei mehr Live-Daten `-Xmx` und `limits.memory` gemeinsam erhöhen. |
| `-Xss512k` | Kleinere Stacks für die verbliebenen Plattform-Threads. Virtual Threads haben dynamische Stacks im Heap, für sie gilt das Flag nicht. |
| `-XX:MaxMetaspaceSize=64m` | Deckelt die Klassenmetadaten. Belegt sind ~6 MB, weil die Klassen im AOT-Cache („Shared class space“) liegen. Ohne Cache wären eher 128m nötig. |
| `-XX:ReservedCodeCacheSize=48m` | Deckelt den JIT-Code-Cache. Mit C1-only belegt ~14 MB, Default wären 240 MB reserviert. |
| `-XX:MaxDirectMemorySize=32m` | Deckelt NIO-Direct-Buffers, damit Off-Heap-Speicher nicht unbemerkt wächst. Ohne Angabe gilt `-Xmx` als Grenze. |
| `-XX:ActiveProcessorCount=1` | Gleich dem CPU-Limit. Ohne Angabe leitet die JVM die CPU-Zahl je nach Version und cgroup-Setup aus der Quota oder den Node-Cores ab und legt dann zu viele GC-, JIT-, ForkJoin- und Carrier-Threads an, die unter der CFS-Quota nur gedrosselt werden. |
| `-XX:TieredStopAtLevel=1` | Nur der C1-Compiler, kein C2. Weniger Compiler-Threads, weniger CPU und Speicher. Auf 1 CPU spart das beim Start ~0,45 s, weil keine C2-Compiler-Threads mit dem Start um den Core konkurrieren (gemessen 0,73–0,80 s statt 1,2–1,3 s). Kostet Spitzendurchsatz bei CPU-lastiger Logik. Für einen I/O-gebundenen Service mit vielen kleinen Pods die bessere Wahl. |
| `-XX:+ExitOnOutOfMemoryError` | Bei einem OOM beendet sich die JVM sofort, statt in undefiniertem Zustand weiterzulaufen. Kubernetes startet den Container neu. |
| `-XX:-UsePerfData` | Kein `/tmp/hsperfdata_*`. Passt zu `readOnlyRootFilesystem`, `jcmd 1` funktioniert trotzdem. |

Die folgenden Flags stehen nur im ENTRYPOINT des Dockerfiles, weil sie zum Image und zum
AOT-Cache gehören. In `JAVA_TOOL_OPTIONS` haben sie nichts zu suchen, ein anderer GC dort bricht
den Start ab (`Multiple garbage collectors selected`):

| Flag | Begründung |
|---|---|
| `-XX:AOTCache=/app/app.aot` | Pfad zum AOT-Cache im Image. |
| `-XX:+UseSerialGC` | Kleinster Footprint bei kleinem Heap, siehe [GC-Guide](./garbage-collector.md). Muss zum AOT-Cache passen. |
| `-XX:+UseCompactObjectHeaders` | JEP 519, ab JDK 25 Produkt-Flag. Objekt-Header 8 statt 12 Byte, typisch 10–20 % weniger Heap bei vielen kleinen Objekten. Muss zum AOT-Cache passen. |
| `-Dspring.aot.enabled=true` | Nutzt zur Laufzeit den beim Build erzeugten AOT-Code. Ohne das Flag ignoriert Spring ihn. |

Für eine Messung `-XX:NativeMemoryTracking=summary` temporär ergänzen (siehe
[Speicher messen](./speicher-messen.md)). Nicht mehr verwendet werden
`-Djava.security.egd=file:/dev/./urandom` (seit JDK 9 wirkungslos, `SecureRandom` blockiert unter
Linux nicht) und G1-Optionen wie `MaxGCPauseMillis`.

Zurück zur [Übersicht](../readme.md).
