# Rohmanifeste und Skripte

Diese Datei erklärt die Kubernetes-Manifeste in `manifests/` und die vier Skripte daneben.
`deploy.sh` und `undeploy.sh` spielen die Manifeste ein und entfernen sie, `last.sh` erzeugt Last,
und `check.sh` zeigt CPU, Speicher, JVM-Flags und Startzeit der laufenden Pods.

Die Manifeste enthalten dieselben Einstellungen wie das Helm-Chart in
[chart/](../chart/chart.md), nur ohne Templating. Die Begründungen für JVM-Flags, Tomcat-Properties
und Limits stehen in der [readme](../readme.md).

## Dateien im Überblick

| Datei | Inhalt |
|---|---|
| [configmap.yaml](configmap.yaml) | ConfigMap `hello-world-config` mit der `application.properties` für Server, Tomcat und Actuator |
| [deployment.yaml](deployment.yaml) | Deployment `hello-world` mit 2 Replicas, JVM-Flags, Probes, Ressourcen und Härtung |
| [service.yaml](service.yaml) | Service `hello-world`, Port 80 auf den App-Port 8080 |
| [poddisruptionbudget.yaml](poddisruptionbudget.yaml) | PodDisruptionBudget mit `minAvailable: 1` |
| [deploy.sh](deploy.sh) | legt den Namespace `demo` an, spielt alle Manifeste ein und wartet auf den Rollout |
| [undeploy.sh](undeploy.sh) | löscht die Manifeste wieder aus `demo` |
| [last.sh](last.sh) | Lasttest mit `hey` über einen Port-Forward auf den Service |
| [check.sh](check.sh) | liest Ressourcenverbrauch, JVM-Werte und Startzeit jedes Pods aus |

Alle Ressourcen tragen nur das Label `app: hello-world`, und alle Selektoren nutzen es.

## Manifeste

### configmap.yaml

Die ConfigMap hat einen Schlüssel `application.properties`. Das Deployment mountet ihn nach
`/config/`, und `SPRING_CONFIG_ADDITIONAL_LOCATION=optional:file:/config/` lässt Spring die Datei
zusätzlich zur eingebauten `application.properties` laden.

Die Datei setzt HTTP/2, die Tomcat-Grenzen
`max-connections=512`, `accept-count=100` und `processor-cache=200`, die Timeouts
`connection-timeout=5s`, `keep-alive-timeout=15s` und `max-keep-alive-requests=50`,
`forward-headers-strategy=framework`, schaltet die Tomcat-MBeans ab und konfiguriert Actuator für
Probes und Prometheus. `server.tomcat.threads.*` fehlt absichtlich, weil die Requests auf Virtual
Threads laufen. Jede Property ist in der readme unter
[Server-/Tomcat-Konfiguration](../readme.md#server-tomcat-konfiguration-configmap) begründet.

Graceful Shutdown (`server.shutdown=graceful`, 30 s `timeout-per-shutdown-phase`) ist seit
Spring Boot 3.4 Default und steht deshalb nicht in der Datei. `management.server.port=8081` fehlt
ebenfalls: Spring AOT wertet den Wert beim Build aus, er steht nur in der eingebauten
`application.properties`.

Eine geänderte ConfigMap startet keine Pods neu, denn das Pod-Template bleibt gleich. Nach
`kubectl apply` auf die ConfigMap braucht es deshalb `kubectl rollout restart -n demo deployment/hello-world`.
Das Helm-Chart löst das über die Annotation `checksum/config`.

### deployment.yaml

| Bereich | Einstellung |
|---|---|
| Replicas und Strategie | `replicas: 2`, `RollingUpdate` mit `maxUnavailable: 0` und `maxSurge: 1` |
| Pod-Annotations | Prometheus-Scrape auf Port 8081 und `/actuator/prometheus`, Istio `nativeSidecar` und `holdApplicationUntilProxyStarts` |
| Pod-Spec | `terminationGracePeriodSeconds: 45` (10 s `preStop` + 30 s Spring + 5 s Puffer), `automountServiceAccountToken: false`, `podAntiAffinity` als `preferred` mit Gewicht 100 über `kubernetes.io/hostname` |
| Pod-Security-Context | `runAsNonRoot`, `runAsUser: 185`, `fsGroup: 185`, `seccompProfile: RuntimeDefault` |
| Container | Name `hello-world`, Image `wlanboy/helloworld:latest` mit `imagePullPolicy: IfNotPresent`, Ports `http` (8080) und `management` (8081) |
| Container-Security-Context | `allowPrivilegeEscalation: false`, `readOnlyRootFilesystem: true`, `capabilities.drop: ["ALL"]` |
| Umgebung | `SPRING_CONFIG_ADDITIONAL_LOCATION`, `TZ=Europe/Berlin`, `JAVA_TOOL_OPTIONS` |
| Probes | Startup 30 × 2 s, Readiness und Liveness alle 10 s, alle mit 5 s Timeout auf Port `management` |
| Shutdown | `preStop` als native Sleep-Action mit 10 s |
| Ressourcen | Requests `100m`, `160Mi`, `128Mi` ephemeral; Limits `1`, `320Mi`, `256Mi` ephemeral |
| Volumes | ConfigMap read-only unter `/config`, `emptyDir` mit `sizeLimit: 64Mi` unter `/tmp` |

`JAVA_TOOL_OPTIONS` enthält dieselben Flags wie `javaOpts` im Chart. Die Kommentare im Manifest
erklären jedes Flag in der Reihenfolge, in der es im Wert steht. Die ausführliche Begründung steht
in der readme unter [JVM-Flags](../readme.md#jvm-flags-java_tool_options). Die Variable ersetzt den
Default aus dem Image vollständig, deshalb muss der komplette Satz Flags hier stehen.

Das Manifest nutzt `latest` mit `IfNotPresent`, damit man lokal ohne Versionsnummern bauen und
testen kann. Ein Node, der `latest` schon gecacht hat, zieht ein neu gepushtes Image dann nicht
nach. Produktiv gehört hier ein fester Tag oder ein Digest hin, siehe den Hinweis in der
[readme](../readme.md#deploy).

### service.yaml

Ein `ClusterIP`-Service mit einem Port `http`, der Port 80 auf den benannten Container-Port `http`
(8080) leitet. Der Management-Port 8081 fehlt absichtlich. Actuator ist über den Service und über
Istio nicht erreichbar, Probes und Prometheus gehen direkt an die Pod-IP.

### poddisruptionbudget.yaml

`minAvailable: 1` lässt bei zwei Replicas während eines Node-Drains höchstens einen Pod gleichzeitig
gehen. `unhealthyPodEvictionPolicy: AlwaysAllow` erlaubt es, Pods zu evicten, die nicht Ready sind.
Sonst blockiert ein Pod in CrashLoopBackOff jeden Drain.

## Skripte

Alle vier Skripte laufen mit `set -euo pipefail` und brechen beim ersten Fehler ab. Sie brauchen
`kubectl` mit Zugriff auf den Cluster.

### deploy.sh

```bash
./manifests/deploy.sh
```

1. Legt den Namespace `demo` an. `kubectl create namespace ... --dry-run=client -o yaml | kubectl apply -f -`
   funktioniert auch, wenn der Namespace schon existiert.
2. Spielt `configmap.yaml`, `deployment.yaml`, `service.yaml` und `poddisruptionbudget.yaml` in
   dieser Reihenfolge per `kubectl apply` ein. Die ConfigMap kommt zuerst, weil das Deployment sie
   mountet.
3. Wartet mit `kubectl rollout status` auf das Deployment `hello-world`.

Der Namespace steht fest im Skript und lässt sich nicht per Umgebungsvariable ändern. Das Skript
setzt kein Label `istio-injection=enabled`. Soll Istio den Sidecar injizieren, muss das Label vor
dem Deploy am Namespace hängen.

Das Image `wlanboy/helloworld:latest` muss vorher gebaut und für den Cluster erreichbar sein, siehe
[service.md](../service/service.md#build).

### undeploy.sh

```bash
./manifests/undeploy.sh
```

Löscht PDB, Service, Deployment und ConfigMap in umgekehrter Reihenfolge aus `demo`. Mit
`--ignore-not-found` läuft das Skript auch durch, wenn einzelne Ressourcen schon fehlen. Der
Namespace selbst bleibt bestehen.

### last.sh

```bash
./manifests/last.sh
REQUESTS=10000 CONCURRENCY=100 ./manifests/last.sh
```

| Variable | Default | Bedeutung |
|---|---|---|
| `NAMESPACE` | `demo` | Namespace des Service |
| `SERVICE` | `hello-world` | Name des Service |
| `DEPLOYMENT` | `hello-world` | Name des Deployments für den Actuator-Forward |
| `LOCAL_PORT` | `8080` | lokaler Port für den App-Forward |
| `MGMT_LOCAL_PORT` | `8081` | lokaler Port für den Actuator-Forward |
| `MGMT_PORT` | `8081` | Actuator-Port im Container |
| `REQUESTS` | `2000` | Requests pro Lauf |
| `CONCURRENCY` | `50` | parallele Verbindungen |
| `IDEMPOTENCY_KEY` | `load-test` | Wert für `/cpu?key=...` |

Der Service leitet nur auf den App-Port 8080 weiter, Actuator lauscht auf 8081. Das Skript braucht
deshalb zwei Port-Forwards:

| Forward | Ziel | Prüf-URL |
|---|---|---|
| App | `svc/hello-world`, `8080:80` | `http://localhost:8080/hello` |
| Actuator | `deploy/hello-world`, `8081:8081` | `http://localhost:8081/actuator/health` |

Für jeden Forward prüft das Skript zuerst mit `curl`, ob unter der Prüf-URL schon etwas antwortet.
Läuft dort bereits ein eigener Port-Forward, nutzt das Skript diesen. Sonst startet es
`kubectl port-forward` im Hintergrund, wartet bis zu zehn Sekunden auf eine Antwort und beendet alle
selbst gestarteten Forwards am Ende per `trap`. `curl -s` ohne `-f` wertet jede HTTP-Antwort als
erreichbar, auch einen 404.

`kubectl port-forward deploy/...` verbindet sich mit genau einem Pod. Die Actuator-Läufe messen also einen
einzelnen Pod, nicht die Verteilung über den Service.

Danach schickt das Lastwerkzeug `hey` vier Läufe mit je `REQUESTS`
Requests und `CONCURRENCY` parallelen Verbindungen:

| Lauf | URL |
|---|---|
| Dienst | `http://localhost:8080/hello` |
| Dienst (Idempotenz) | `http://localhost:8080/cpu?key=${IDEMPOTENCY_KEY}` |
| Actuator Health | `http://localhost:8081/actuator/health` |
| Prometheus Metrics | `http://localhost:8081/actuator/prometheus` |

`hey` muss lokal installiert sein.

### check.sh

```bash
./manifests/check.sh
NAMESPACE=demo INTERVAL=10 ./manifests/check.sh
```

| Variable | Default | Bedeutung |
|---|---|---|
| `NAMESPACE` | `demo` | Namespace der Pods |
| `SELECTOR` | `app=hello-world` | Label-Selector der Pods |
| `INTERVAL` | `5` | Messfenster in Sekunden für CPU-Verbrauch und Throttling |

Das Skript ruft zuerst `kubectl top pods` auf. Ohne metrics-server meldet es das und macht
weiter. Danach liest es für jeden Pod nacheinander folgende Werte aus dem Container `hello-world`:

1. CPU-Request und CPU-Limit aus der Pod-Spec.
2. Die cgroup-Version. Bei cgroup v2 liest es `cpu.stat` zweimal im Abstand von `INTERVAL`
   Sekunden und berechnet daraus die verbrauchte CPU-Zeit in Prozent des Limits und den Anteil
   gedrosselter Perioden. Dazu zeigt es `cpu.pressure` (PSI) und `cpu.max`. Bei cgroup v1 nutzt es
   `cpuacct.usage`, `cpu.stat` und `cpu.cfs_quota_us`.
3. Den Speicher. `memory.current` und `memory.max` (v1: `memory.usage_in_bytes` und
   `memory.limit_in_bytes`) zeigen den Verbrauch relativ zum Limit, `VmRSS` aus `/proc/1/status`
   den RSS des Java-Prozesses.
4. Die effektiven JVM-Speicherwerte. Das Skript liest `JAVA_TOOL_OPTIONS` aus `/proc/1/environ`
   des laufenden Prozesses und startet damit im Container `java -XX:+PrintFlagsFinal -version`.
   Ausgegeben werden `MaxHeapSize`, `InitialHeapSize`, `MaxMetaspaceSize`, `MaxDirectMemorySize`
   und `UsePerfData`. Das sind konfigurierte Grenzen, keine Live-Belegung.
5. Aus den Container-Logs die Zeile mit `AOT-processed` und die Zeile
   `Started ... in ... seconds`.

`INTERVAL` gilt pro Pod, bei zwei Pods dauert der Lauf also mindestens zweimal `INTERVAL`. Das
Skript ruft im Container `sh`, `cat` und `awk` auf. Das UBI-Runtime-Image enthält kein `jcmd`. Für
echte Heap- und NMT-Werte beschreibt die readme unter [Speicher messen](../readme.md#speicher-messen)
einen Ephemeral Container. [check.py](../check.py) im Hauptverzeichnis ist ein Python-Nachbau von
`check.sh` mit eingefärbter Ausgabe.

## Typischer Ablauf

```bash
docker build -t wlanboy/helloworld:latest service/
./manifests/deploy.sh

# Terminal 1: Last erzeugen
./manifests/last.sh

# Terminal 2: währenddessen Verbrauch ansehen
./manifests/check.sh

./manifests/undeploy.sh
```

Die readme nennt außerdem `kubectl apply -f manifests/`. Dieser Befehl spielt alle YAML-Dateien im
aktuellen Namespace des kubeconfig-Kontexts ein, wartet nicht auf den Rollout und legt keinen
Namespace an.
