# Helm-Chart hello-world

Diese Datei erklärt das Helm-Chart in `chart/`, das den Spring-Boot-Service mit zwei Replicas
deployt. Sie geht `Chart.yaml`, `values.yaml` und jedes Template durch, beschreibt Probes,
Ressourcen und das PodDisruptionBudget und listet die Befehle für Install, Upgrade und Rollback.

Die Begründungen für JVM-Flags, Tomcat-Properties und Limits stehen in der [readme](../readme.md).
Das Chart mit HorizontalPodAutoscaler beschreibt [chart-hpa.md](../chart-hpa/chart-hpa.md).

## Dateien im Überblick

| Datei | Inhalt |
|---|---|
| [Chart.yaml](Chart.yaml) | Name, Typ und Versionen des Charts |
| [values.yaml](values.yaml) | alle einstellbaren Werte, inklusive JVM-Flags und `application.properties` |
| [templates/_helpers.tpl](templates/_helpers.tpl) | Namens- und Label-Helfer |
| [templates/deployment.yaml](templates/deployment.yaml) | Deployment mit Probes, Security-Context, Ressourcen und Volumes |
| [templates/service.yaml](templates/service.yaml) | `ClusterIP`-Service auf den App-Port |
| [templates/configmap.yaml](templates/configmap.yaml) | ConfigMap mit der `application.properties` aus `config` |
| [templates/poddisruptionbudget.yaml](templates/poddisruptionbudget.yaml) | PodDisruptionBudget, abschaltbar |
| [templates/NOTES.txt](templates/NOTES.txt) | Ausgabe nach `helm install` und `helm upgrade` |
| [.helmignore](.helmignore) | schließt `.git/`, `.gitignore` und Editor-Backups vom Paket aus |

## Chart.yaml

Das Chart heißt `hello-world`, hat `type: application` und `apiVersion: v2` (Helm 3). Die
Chart-Version ist `0.1.0`, die `appVersion` ist `"1.0.0"`. Die `appVersion` landet im Label
`app.kubernetes.io/version`, den Image-Tag bestimmt sie nicht. Der kommt aus `image.tag`.

## values.yaml

### Name und Replicas

| Wert | Default | Wirkung |
|---|---|---|
| `nameOverride` | `""` | ersetzt den Chart-Namen im Ressourcennamen |
| `fullnameOverride` | `""` | ersetzt den kompletten Ressourcennamen |
| `replicaCount` | `2` | Anzahl der Pods |

Ohne Override heißen alle Ressourcen `hello-world`, die ConfigMap `hello-world-config`. Der
Release-Name geht nicht in den Namen ein. Zwei Releases dieses Charts im selben Namespace
kollidieren deshalb, und die Rohmanifeste aus [manifests/](../manifests/manifests.md) erzeugen
dieselben Namen. Pro Namespace darf deshalb nur eine der beiden Varianten laufen.

### Image

| Wert | Default |
|---|---|
| `image.repository` | `wlanboy/helloworld` |
| `image.tag` | `latest` |
| `image.pullPolicy` | `Always` |

Mit `Always` zieht jeder neue Pod das Image aus der Registry. Ein `helm upgrade` mit
unverändertem `latest` rendert aber dasselbe Manifest und startet keinen Rollout. Nach einem
neuen Push braucht es deshalb `kubectl rollout restart`, siehe [Upgrade](#upgrade). Die
Rohmanifeste nutzen dagegen `IfNotPresent`.

### Pod-Annotations

| Annotation | Wert | Wirkung |
|---|---|---|
| `prometheus.io/scrape` | `"true"` | Prometheus scrapt den Pod |
| `prometheus.io/port` | `"8081"` | Scrape-Port ist der Management-Port |
| `prometheus.io/path` | `/actuator/prometheus` | Pfad des Actuator-Endpunkts |
| `sidecar.istio.io/nativeSidecar` | `"true"` | Istio injiziert Envoy als nativen Sidecar, der vor der App startet und nach ihr endet |
| `proxy.istio.io/config` | `{"holdApplicationUntilProxyStarts": true}` | Fallback für Istio-Versionen ohne native Sidecars |

Ohne Istio im Cluster haben die beiden Istio-Annotations keine Wirkung. Die Begründung steht in
der readme unter [Graceful Shutdown & Istio](../readme.md#graceful-shutdown--istio).

### Pod-Einstellungen und Security-Context

| Wert | Default | Wirkung |
|---|---|---|
| `terminationGracePeriodSeconds` | leer | Zeit bis SIGKILL. Leer rechnet das Template `shutdown.preStopSeconds + shutdown.appSeconds + shutdown.bufferSeconds` (45 s), ein expliziter Wert überschreibt die Summe |
| `automountServiceAccountToken` | `false` | kein Kubernetes-API-Token im Pod |
| `podAntiAffinity.enabled` | `true` | verteilt die Replicas auf verschiedene Nodes |
| `podAntiAffinity.weight` | `100` | Gewicht der `preferred`-Regel |
| `podSecurityContext` | `runAsNonRoot`, `runAsUser: 185`, `fsGroup: 185`, `seccompProfile: RuntimeDefault` | UID 185 ist der Standarduser des UBI-Images |
| `containerSecurityContext` | `allowPrivilegeEscalation: false`, `readOnlyRootFilesystem: true`, `runAsNonRoot: true`, `capabilities.drop: ["ALL"]` | Grundhärtung des Containers |

### Service und Ports

| Wert | Default | Wirkung |
|---|---|---|
| `service.type` | `ClusterIP` | nur clusterintern erreichbar |
| `service.port` | `80` | Port des Service |
| `ports.http` | `8080` | Container-Port der App |
| `ports.management` | `8081` | Container-Port von Actuator |

`ports.management` ändert nur den Container-Port im Deployment. Auf welchem Port Actuator
lauscht, legt `management.server.port=8081` in der eingebauten `application.properties` fest.
Spring AOT wertet diesen Wert beim Build aus, siehe
[Build-Zeit-Properties](../readme.md#build-zeit-properties-applicationproperties). Beide Werte
müssen also zusammenpassen.

### Umgebung und JVM-Flags

`env` enthält `TZ: "Europe/Berlin"` und `SPRING_CONFIG_ADDITIONAL_LOCATION: "optional:file:/config/"`.
Die zweite Variable lässt Spring die gemountete ConfigMap unter `/config/` zusätzlich zur
eingebauten `application.properties` laden. Mit `optional:` startet die App auch ohne die Datei.

`javaOpts` landet als `JAVA_TOOL_OPTIONS` im Container und ersetzt damit den Default aus dem
Image komplett:

```
-XX:+ExitOnOutOfMemoryError -Xms64m -Xmx128m -Xss512k -XX:MaxMetaspaceSize=64m
-XX:ReservedCodeCacheSize=48m -XX:MaxDirectMemorySize=32m -XX:-UsePerfData
-XX:ActiveProcessorCount=1 -XX:TieredStopAtLevel=1
```

Jedes Flag ist in der readme unter [JVM-Flags](../readme.md#jvm-flags-java_tool_options)
begründet. `-XX:+UseSerialGC`, `-XX:+UseCompactObjectHeaders` und `-Dspring.aot.enabled=true`
stehen nur im `ENTRYPOINT` des Images, weil sie zum AOT-Cache gehören. In `javaOpts` haben sie
nichts zu suchen: Ein anderer GC dort verhindert den Start (`Multiple garbage collectors selected`).
Für eine Speichermessung lässt sich `-XX:NativeMemoryTracking=summary` per `--set javaOpts=...`
ergänzen, siehe [Speicher messen](../readme.md#speicher-messen).

### Ressourcen, Probes und Shutdown

`resources`, `startupProbe`, `readinessProbe` und `livenessProbe` beschreiben die Abschnitte
[Probes](#probes) und [Ressourcen](#ressourcen). Dazu kommen:

| Wert | Default | Wirkung |
|---|---|---|
| `shutdown.preStopSeconds` | `10` | Wartezeit vor SIGTERM, damit Service und Istio den Pod aus dem Routing nehmen |
| `shutdown.appSeconds` | `30` | Zeit für den Graceful Shutdown von Spring, gleich dem Default von `spring.lifecycle.timeout-per-shutdown-phase` |
| `shutdown.bufferSeconds` | `5` | Puffer vor dem SIGKILL |
| `tmpSizeLimit` | `64Mi` | `sizeLimit` des `emptyDir` unter `/tmp` |

### PDB-Werte

`podDisruptionBudget` hat die Felder `enabled: true`, `minAvailable: 1` und
`unhealthyPodEvictionPolicy: AlwaysAllow`. Details stehen unter
[PodDisruptionBudget](#poddisruptionbudget).

### config

`config` ist der komplette Inhalt der `application.properties`, die das Template
`configmap.yaml` in die ConfigMap schreibt. Der Inhalt entspricht
[manifests/configmap.yaml](../manifests/configmap.yaml): Graceful Shutdown mit 30 s, HTTP/2,
Tomcat-Grenzen (`max-connections=512`, `accept-count=100`, `processor-cache=200`), kurze
Timeouts, `forward-headers-strategy=framework`, abgeschaltete Tomcat-MBeans und die
Actuator-Einstellungen für Probes und Prometheus. Die Tabelle mit allen Properties steht in der
readme unter [Server-/Tomcat-Konfiguration](../readme.md#server-tomcat-konfiguration-configmap).

Properties, die Beans an- oder abschalten, wirken hier nicht. Spring AOT hat sie beim Build schon
festgeschrieben. `management.server.port` steht deshalb nur in der eingebauten
`application.properties`.

## Templates

### _helpers.tpl

| Helfer | Ergebnis |
|---|---|
| `hello-world.name` | Chart-Name, auf 63 Zeichen gekürzt |
| `hello-world.fullname` | `fullnameOverride`, sonst `nameOverride`, sonst der Chart-Name, jeweils auf 63 Zeichen gekürzt |
| `hello-world.selectorLabels` | nur `app: <fullname>` |
| `hello-world.chart` | `<name>-<version>` für das Label `helm.sh/chart` |
| `hello-world.labels` | `app` plus `app.kubernetes.io/name`, `instance`, `version`, `managed-by` und `helm.sh/chart` |

Der Selector bleibt bewusst bei `app`. `spec.selector` eines Deployments ist unveränderlich,
eine Änderung dort ließe jedes `helm upgrade` scheitern. Die Standard-Labels stehen deshalb nur
in `labels`.

### deployment.yaml

Das Template baut das Deployment in dieser Reihenfolge auf:

1. `replicas` aus `replicaCount`, `revisionHistoryLimit: 2` und die Strategie `RollingUpdate`
   mit `maxUnavailable: 0` und `maxSurge: 1`. Während eines Rollouts fehlt kein Pod, kurzzeitig
   läuft ein dritter.
2. Im Pod-Template die Annotation `checksum/config` mit dem SHA-256 der gerenderten ConfigMap.
   Ändert sich `config`, ändert sich das Pod-Template, und `helm upgrade` rollt neue Pods aus.
   Danach folgen die `podAnnotations`.
3. `terminationGracePeriodSeconds` (explizit gesetzt oder als Summe aus `shutdown.*`),
   `automountServiceAccountToken` und, falls aktiviert, die
   `podAntiAffinity` als `preferredDuringSchedulingIgnoredDuringExecution` mit
   `topologyKey: kubernetes.io/hostname`.
4. Der Pod-Security-Context aus `podSecurityContext`.
5. Ein Container mit dem Namen `hello-world` (der `fullname`), Image aus `image.repository` und
   `image.tag`, den Ports `http` und `management` und dem Container-Security-Context.
6. Die Umgebung. Jeder Eintrag aus `env` wird zu einer Variable, danach kommt
   `JAVA_TOOL_OPTIONS` mit dem getrimmten Inhalt von `javaOpts`.
7. Startup-, Readiness- und Liveness-Probe als `httpGet` mit Pfad und Port aus den Values.
8. `lifecycle.preStop.sleep.seconds` aus `shutdown.preStopSeconds`. Das ist die native Sleep-Action,
   der Kubelet wartet selbst, und das Image braucht keine Shell.
9. `resources` aus den Values.
10. Zwei Volumes. `config` mountet die ConfigMap read-only nach `/config`, `tmp` ist ein
    `emptyDir` mit `sizeLimit` aus `tmpSizeLimit` unter `/tmp`.

`/tmp` ist wegen `readOnlyRootFilesystem` das einzige beschreibbare Verzeichnis. Tomcat legt
dort sein Work-Dir ab, die JVM den Attach-Socket für `jcmd`.

[check.sh](../manifests/check.sh) und [check.py](../check.py) erwarten den Container-Namen
`hello-world`. Mit `fullnameOverride` oder `nameOverride` ändert sich dieser Name.

### service.yaml

Ein Service vom Typ `service.type` mit dem Selector `app: hello-world`. Er hat genau einen Port
`http`, der `service.port` (80) auf den benannten Container-Port `http` (8080) weiterleitet. Der
Management-Port 8081 fehlt absichtlich. Actuator ist damit über den Service und über Istio nicht
erreichbar, Probes und Prometheus gehen direkt an die Pod-IP.

Der Port heißt `http`. Istio spricht deshalb HTTP/1.1 zur App, `server.http2.enabled=true` wirkt
hinter Envoy nicht.

### configmap.yaml

Die ConfigMap heißt `<fullname>-config` und hat einen Schlüssel `application.properties` mit dem
Inhalt von `config`. Das Deployment mountet sie nach `/config/`.

### poddisruptionbudget.yaml

Helm rendert das PDB nur bei `podDisruptionBudget.enabled: true`. Es setzt `minAvailable` und,
falls gesetzt, `unhealthyPodEvictionPolicy`. Der Selector ist derselbe wie im Deployment.

### NOTES.txt

Nach `helm install` und `helm upgrade` gibt Helm den Namespace aus, den Befehl für
`kubectl rollout status` und einen Port-Forward auf den Service
(`kubectl port-forward svc/hello-world 8080:80`).

## Probes

Alle drei Probes fragen den Management-Port `management` (8081) ab.

| Probe | Pfad | Takt | Timeout | Schwelle |
|---|---|---|---|---|
| `startupProbe` | `/actuator/health/readiness` | alle 2 s | 5 s | 30 Fehlschläge |
| `readinessProbe` | `/actuator/health/readiness` | alle 10 s, kein Delay | 5 s | 3 Fehlschläge |
| `livenessProbe` | `/actuator/health/liveness` | alle 10 s, kein Delay | 5 s | 3 Fehlschläge |

Die Startup-Probe gibt dem Pod 30 × 2 s = 60 s zum Starten. Solange sie nicht erfolgreich war,
laufen Readiness und Liveness nicht, deshalb brauchen beide kein `initialDelaySeconds`. Der
Timeout liegt mit 5 s über dem Kubernetes-Default von 1 s, weil auf einem Core eine GC-Pause den
Actuator-Aufruf über 1 s ziehen kann.

Nach drei fehlgeschlagenen Readiness-Proben nimmt Kubernetes den Pod aus den Endpoints des
Service. Nach drei fehlgeschlagenen Liveness-Proben startet Kubernetes den Container neu. Die
Endpunkte `liveness` und `readiness` sind ab Spring Boot 4 immer aktiv, dafür braucht `config`
keinen Eintrag.

## Ressourcen

| | Request | Limit |
|---|---|---|
| CPU | `100m` | `1` |
| Speicher | `160Mi` | `320Mi` |
| `ephemeral-storage` | `128Mi` | `256Mi` |

Das CPU-Limit 1 passt zu `-XX:ActiveProcessorCount=1`. Der Speicher-Request liegt knapp über dem
gemessenen RSS unter Last. Das Limit deckt den Heap von 128 MB und die Off-Heap-Bereiche ab. Die
Rechnung steht in der readme unter [Resource-Limits](../readme.md#resource-limits). `-Xmx` in
`javaOpts` und `resources.limits.memory` müssen sich immer gemeinsam ändern.

## PodDisruptionBudget

Das PDB mit `minAvailable: 1` sorgt dafür, dass bei einem Node-Drain, einem Downscale des
Cluster-Autoscalers oder `kubectl evict` immer mindestens ein Pod läuft. Gegen Crashes und
OOM-Kills hilft es nicht, dafür sorgt die Pod-AntiAffinity über mehrere Nodes.

`unhealthyPodEvictionPolicy: AlwaysAllow` erlaubt es, Pods zu evicten, die nicht Ready sind,
etwa in CrashLoopBackOff. Mit dem Default `IfHealthyBudget` blockiert ein kaputter Pod jeden
Node-Drain. Das Feld ist seit Kubernetes 1.31 GA.

`minAvailable` muss kleiner als `replicaCount` sein. Bei `replicaCount: 1` und `minAvailable: 1`
blockiert das Budget jede freiwillige Disruption. In diesem Fall gehört
`podDisruptionBudget.enabled` auf `false`, oder es laufen mehr Replicas.

## Installieren und aktualisieren

Die Beispiele nutzen den Release-Namen `hello-world` und den Namespace `demo`, den auch
[deploy.sh](../manifests/deploy.sh) und [check.sh](../manifests/check.sh) verwenden.

### Vorbereitung

```bash
docker build -t wlanboy/helloworld:latest service/

helm lint chart
helm template hello-world chart
```

Für den Istio-Sidecar braucht der Namespace das Label `istio-injection=enabled`:

```bash
kubectl create namespace demo
kubectl label namespace demo istio-injection=enabled
```

### Install

```bash
helm install hello-world chart --namespace demo --create-namespace
helm status hello-world --namespace demo
```

Einzelne Werte lassen sich per `--set` oder mit einer eigenen Values-Datei ändern:

```bash
helm install hello-world chart --namespace demo \
  --set image.tag=1.0.0 \
  --set replicaCount=3

helm install hello-world chart --namespace demo -f my-values.yaml
```

### Upgrade

```bash
helm upgrade hello-world chart --namespace demo
# oder Install und Upgrade in einem Schritt, so steht es auch in der readme
helm upgrade --install hello-world chart --namespace demo

kubectl rollout status -n demo deployment/hello-world
```

Mit dem Plugin `helm-diff` zeigt `helm diff upgrade hello-world chart --namespace demo` vorher die
Änderungen.

Hat sich nur das Image unter `latest` geändert, sieht `helm upgrade` keinen Unterschied. Neue Pods
erzwingt dann ein Rollout-Restart, und wegen `pullPolicy: Always` ziehen sie das neue Image:

```bash
kubectl rollout restart -n demo deployment/hello-world
kubectl rollout status -n demo deployment/hello-world
```

## Status, Rollback und Deinstallation

```bash
helm status hello-world --namespace demo
helm get values hello-world --namespace demo
helm history hello-world --namespace demo
kubectl get pods,deploy,svc,pdb,configmap -n demo -l app=hello-world

helm rollback hello-world <REVISION> --namespace demo

helm uninstall hello-world --namespace demo
```

## Unterschiede zu den Rohmanifesten

JVM-Flags, Ressourcen, Probes und die ConfigMap sind in `chart/` und
[manifests/](../manifests/manifests.md) gleich. Abweichungen gibt es an diesen Stellen:

| | `chart/` | `manifests/` |
|---|---|---|
| `imagePullPolicy` | `Always` | `IfNotPresent` |
| Rollout bei geänderter ConfigMap | automatisch über `checksum/config` | nur per `kubectl rollout restart` |
| `revisionHistoryLimit` | `2` | nicht gesetzt |
| Labels | `app` plus `app.kubernetes.io/*` und `helm.sh/chart` | nur `app` |
| Namespace | per `--namespace` | `demo`, fest in `deploy.sh` |
