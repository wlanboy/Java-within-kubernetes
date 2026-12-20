# Resource-Limits

| Setting | Wert | Begründung |
|---|---|---|
| `limits.cpu` | `1` | Gleich `ActiveProcessorCount=1`. Serial GC kann den einen Core voll nutzen. |
| `requests.cpu` | `100m` | Im Leerlauf nahe 0. Erlaubt dichtes Packen der Pods auf den Nodes. Start und Lastspitzen bursten bis zum Limit. |
| `limits.memory` | `320Mi` | Rechnung siehe unten. |
| `requests.memory` | `160Mi` | Gemessener RSS unter Last (111–127 MiB) plus Puffer. |
| `ephemeral-storage` | `128Mi` / `256Mi` | Logs und `/tmp`. Das Limit deckelt Ausreißer wie Heap-Dumps. |

Rechnung für `limits.memory`, mit den gemessenen Werten (Docker, `-m 384m`, 170k Requests):

| Bereich | Obergrenze | gemessen (NMT committed) |
|---|---|---|
| Heap | 128 MB (`-Xmx`) | 64 MB (`-Xms`), davon ~30 MB belegt |
| AOT-Cache | 56 MiB (Dateigröße) | 52 MB |
| Code-Cache | 48 MB (`ReservedCodeCacheSize`) | 14 MB |
| Metaspace | 64 MB (`MaxMetaspaceSize`) | 6 MB |
| Direct Memory | 32 MB (`MaxDirectMemorySize`) | gering |
| Threads, GC, Sonstiges | ~20 MB | ~10 MB |
| **Summe** | **~350 MB** | **146 MB** |

Die Summe aller Obergrenzen liegt über 320Mi. Realistisch ist aber nur der Heap ganz ausgereizt,
Metaspace und Code-Cache bleiben weit unter ihren Deckeln. Mit vollem Heap und den gemessenen
Off-Heap-Werten landet man bei ~260 MB, das lässt ~60 MiB Puffer. `-Xmx` und `limits.memory`
deshalb immer gemeinsam ändern.

Zurück zur [Übersicht](../readme.md).
