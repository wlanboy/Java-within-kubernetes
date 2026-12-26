# Java 25 Hello World in Kubernetes

Beispiel-Deployment für einen Spring-Boot-Service (Tomcat) auf Java 25 mit Spring AOT,
JDK-AOT-Cache und JVM-Tuning für wenig CPU und RAM. Dazu Kubernetes-Manifeste und zwei
Helm-Charts, gedacht für den Betrieb hinter einem Istio-Sidecar. Lokal funktioniert alles
genauso, die Istio-Annotations sind dann ohne Wirkung.

Die Doku beschreibt den aktuellen Stand und begründet jede Einstellung. Wann sich was
geändert hat, steht in [change.md](change.md).

Der Service liefert unter `GET /llms.txt` eine Kurzbeschreibung für LLMs nach
[llmstxt.org](https://llmstxt.org/) aus, die Quelle liegt in
[service/src/main/resources/static/llms.txt](service/src/main/resources/static/llms.txt).

Die Verzeichnisse haben eigene Erklärungen:

| Datei | Inhalt |
|---|---|
| [service/service.md](service/service.md) | Spring-Boot-Service, Dockerfile Schritt für Schritt, `src/layers.xml`, Verteilung der JVM-Flags, Build |
| [chart/chart.md](chart/chart.md) | Helm-Chart mit allen Values und Templates, Probes, Ressourcen, PDB, Helm-Befehle |
| [manifests/manifests.md](manifests/manifests.md) | Rohmanifeste und die Skripte `deploy.sh`, `check.sh`, `last.sh`, `undeploy.sh` |
| [chart-hpa/chart-hpa.md](chart-hpa/chart-hpa.md) | Helm-Befehle und Lasttest für das Chart mit HorizontalPodAutoscaler (Prometheus Adapter) |
| [chart-keda/chart-keda.md](chart-keda/chart-keda.md) | Dasselbe mit KEDA `ScaledObject` statt HPA plus Prometheus Adapter |
| [tekton/readme.md](tekton/readme.md) | Image-Build im Cluster mit Tekton und BuildKit |

## Aspekte

Jeder Aspekt hat eine eigene Datei in [docs/](docs/).

| Aspekt | Inhalt |
|---|---|
| [Ergebnis in Zahlen](docs/ergebnis.md) | Messwerte vorher und nachher |
| [Deploy](docs/deploy.md) | Manifeste, Helm, Image-Tag |
| [Docker-Image](docs/docker-image.md) | Zwei Stages, Spring AOT, JDK-AOT-Cache |
| [Minimaler Tomcat](docs/minimaler-tomcat.md) | Tomcat ohne WebSocket und EL |
| [Build-Zeit-Properties (application.properties)](docs/build-properties.md) | `application.properties` zur Build-Zeit |
| [Server-/Tomcat-Konfiguration (ConfigMap)](docs/tomcat-konfiguration.md) | Server-Properties per ConfigMap |
| [JVM-Flags (JAVA_TOOL_OPTIONS)](docs/jvm-flags.md) | Flags in `JAVA_TOOL_OPTIONS` |
| [Garbage-Collector-Guide](docs/garbage-collector.md) | Wahl des GC |
| [Resource-Limits](docs/resource-limits.md) | requests und limits |
| [Speicher messen](docs/speicher-messen.md) | NMT, cgroup, RSS |
| [Graceful Shutdown & Istio](docs/graceful-shutdown.md) | Shutdown mit Istio-Sidecar |
| [Verfügbarkeit & Sicherheit](docs/verfuegbarkeit-sicherheit.md) | PDB, Spread, Security-Context |
| [Geprüft, aber bewusst nicht umgesetzt](docs/nicht-umgesetzt.md) | Geprüfte, verworfene Vorschläge |
