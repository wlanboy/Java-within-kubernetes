# Garbage-Collector-Guide

| GC | Funktionsweise | Pausen | Overhead | Geeignet für |
|---|---|---|---|---|
| **Serial** (`-XX:+UseSerialGC`) | ein Thread, Stop-the-World | bei < 200 MB Heap einstellige ms | minimal, keine GC-Threads | 1 (v)CPU, kleine Heaps, viele kleine Pods |
| **Parallel** (`-XX:+UseParallelGC`) | mehrere Threads, Stop-the-World | länger, aber seltener | mittel, skaliert mit Cores | Batch-Jobs mit ≥ 2 Cores, Pausen egal |
| **G1** (`-XX:+UseG1GC`) | regionenbasiert, teils nebenläufig | Ziel per `MaxGCPauseMillis`, meist 10–100 ms | höher (Remembered Sets, mehr Threads) | normale Services mit ≥ 2 Cores und mehreren GB Heap |
| **ZGC** (`-XX:+UseZGC`) | fast vollständig nebenläufig | < 1–10 ms, unabhängig von der Heap-Größe | deutlich mehr RAM und CPU | latenzkritisch, große Heaps (≥ 4–8 GB), genug CPU-Reserve |
| **Shenandoah** (`-XX:+UseShenandoahGC`) | ähnlich ZGC | < 10 ms | ähnlich ZGC, etwas weniger RAM | latenzkritisch, wenn ZGC nicht passt |

Ohne explizite Angabe wählt die JVM G1, wenn sie mindestens 2 CPUs und 1792 MB RAM sieht,
sonst Serial. Das hängt vom Container ab, deshalb den GC immer explizit setzen. Beim AOT-Cache
ist das ohnehin Pflicht.

**Entscheidung für dieses Repo.** Bei 1 CPU und 128 MB Heap fällt die Wahl auf Serial GC. Parallele oder nebenläufige
Collectors legen mehrere Threads an, die sich unter der CFS-Quota gegenseitig drosseln. Im
MirrorService-Projekt lag der RSS mit G1 bei ~210 MiB, mit ZGC am OOM-Limit von 256 MiB.

**Wann wechseln.** Bekommt der Service ≥ 2 Cores und mehrere GB Heap, auf G1 wechseln, bei harten
Latenzanforderungen ZGC prüfen. Dafür müssen Dockerfile (Training und ENTRYPOINT), `javaOpts`,
`ActiveProcessorCount` und das CPU-Limit gemeinsam angepasst werden. ZGC unter JDK 25 verliert
einen Teil des AOT-Cache-Effekts (siehe oben).

Zurück zur [Übersicht](../readme.md).
