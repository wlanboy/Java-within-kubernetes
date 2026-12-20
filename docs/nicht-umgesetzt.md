# Geprüft, aber bewusst nicht umgesetzt

| Vorschlag | Warum nicht |
|---|---|
| `-XX:TieredStopAtLevel=1` entfernen | Kostet auf 1 CPU ~0,45 s Startzeit und mehr CPU, bringt dafür mehr Spitzendurchsatz. Bleibt, bis Lasttests den Durchsatz pro Pod als Engpass zeigen. |
| `requests.memory` = `limits.memory` | Würde 320Mi pro Pod reservieren, gemessen sind ~120 MiB. Das Eviction-Risiko bei knappem Node-Speicher ist für dieses Beispiel akzeptiert. |
| Jetty statt Tomcat | Bringt nur einige MB und Threads. Tomcat bleibt bewusst. |
| Native Image (GraalVM) | Startet schneller und braucht weniger RAM, aber längerer Build und andere Einschränkungen. Der JVM-Weg mit AOT-Cache ist hier der Standard. |
| `enableServiceLinks: false` | Geringer Nutzen (weniger Umgebungsvariablen bei vielen Services im Namespace). |
| Probes auf dem Hauptport (`management.endpoint.health.probes.add-additional-paths=true`) | Probes bleiben auf 8081. Einschränkung: Hängt nur der Connector auf 8080, merkt die Probe das nicht. |
| Fester Image-Tag statt `latest` | Für dieses Beispiel-Repo bewusst `latest`, siehe [Deploy](./deploy.md). |
| Port 8081 aus den Helm-Values templaten | `management.server.port` muss wegen Spring AOT in der eingebauten `application.properties` stehen. Im Chart wäre er faktisch nicht änderbar. |
| CPU-Limit entfernen oder In-Place Pod Resize als Start-Boost | CPU-Limit 1 passt zu `ActiveProcessorCount=1` und Serial GC. Mit dem AOT-Cache ist der CPU-intensive Start ohnehin kurz. |

Zurück zur [Übersicht](../readme.md).
