# Spring-Boot-Service

Diese Datei erklärt den Spring-Boot-Service in `service/`. Sie beschreibt Code und Abhängigkeiten,
geht das Dockerfile Schritt für Schritt durch, erklärt die Layer aus `src/layers.xml`, die
Verteilung der JVM-Flags und die Build-Befehle.

Spring AOT, den JDK-AOT-Cache mit Messwerten und die Begründung jedes JVM-Flags beschreiben die
Dateien in [docs/](../docs/).

## Dateien im Überblick

| Datei | Inhalt |
|---|---|
| [pom.xml](pom.xml) | Maven-Projekt mit Spring Boot 4.1.2, Java 25 und eigener Layer-Konfiguration |
| [Dockerfile](Dockerfile) | Multi-Stage-Build auf UBI 10 mit Spring AOT und JDK-AOT-Cache |
| [.dockerignore](.dockerignore) | Allowlist für den Build-Context |
| [src/layers.xml](src/layers.xml) | Aufteilung des JARs in sechs Docker-Layer |
| [src/main/resources/application.properties](src/main/resources/application.properties) | Properties, die schon beim Build feststehen müssen |
| [src/main/resources/static/index.html](src/main/resources/static/index.html) | Startseite mit Links auf die Endpunkte |
| [src/main/resources/static/llms.txt](src/main/resources/static/llms.txt) | Beschreibung des Service für LLMs nach llmstxt.org |
| `src/main/java/com/example/helloworld/` | Anwendung und drei Controller |
| `src/test/java/com/example/helloworld/` | ein `@SpringBootTest`, der den Context lädt, und ein `@WebMvcTest` für `/llms.txt` |
| `mvnw`, `mvnw.cmd`, `.mvn/wrapper/` | Maven Wrapper, lädt Maven 3.9.16 |

## Anwendung

| Klasse | Aufgabe |
|---|---|
| `HelloworldApplication` | Einstiegspunkt mit `@SpringBootApplication`, in der `pom.xml` als `start-class` eingetragen |
| `HelloController` | `GET /hello` und `GET /cpu?key=...` |
| `IndexController` | `GET /` leitet per `forward:` auf die statische `index.html` weiter |
| `LlmsTxtController` | `GET /llms.txt` liefert `static/llms.txt` als `text/plain;charset=UTF-8` aus |

| Endpoint | Port | Antwort |
|---|---|---|
| `GET /` | 8080 | Startseite mit Links auf `/hello` und `/cpu?key=demo` |
| `GET /hello` | 8080 | zählt einen `AtomicLong` hoch und gibt den neuen Wert zurück |
| `GET /cpu?key=...` | 8080 | Idempotency-Key-Pattern. Derselbe `key` liefert immer denselben, beim ersten Aufruf vergebenen Wert aus einer `ConcurrentHashMap`. |
| `GET /llms.txt` | 8080 | Beschreibung des Service für LLMs ([llmstxt.org](https://llmstxt.org/)) |
| `GET /actuator/health/liveness` | 8081 | Liveness für Kubernetes |
| `GET /actuator/health/readiness` | 8081 | Readiness für Kubernetes |
| `GET /actuator/info` | 8081 | Actuator-Info |
| `GET /actuator/prometheus` | 8081 | Metriken im Prometheus-Format |

Zähler und Map liegen im Speicher des Pods. Jeder Pod zählt für sich, und nach einem Neustart
beginnt der Zähler wieder bei 1.

Die eingebaute [application.properties](src/main/resources/application.properties) setzt nur
vier Werte. `spring.application.name=helloworld`, `management.server.port=8081`,
`management.endpoints.web.exposure.include=health,info,prometheus` und
`spring.threads.virtual.enabled=true`. Die letzten drei wertet Spring AOT beim Build aus, zur
Laufzeit aus der ConfigMap gesetzt hätten sie keine Wirkung. Die Begründung steht in der Doku
unter [Build-Zeit-Properties](../docs/build-properties.md). Alle
übrigen Server- und Actuator-Einstellungen kommen aus der ConfigMap.

## Abhängigkeiten

Die [pom.xml](pom.xml) erbt von `spring-boot-starter-parent` 4.1.2 und setzt `java.version` auf 25.

| Abhängigkeit | Zweck |
|---|---|
| `spring-boot-starter-webmvc` | Spring MVC mit Tomcat, ohne `tomcat-embed-websocket` und `tomcat-embed-el` |
| `spring-boot-starter-actuator` | Health-Endpunkte und Metriken |
| `micrometer-registry-prometheus` | Endpunkt `/actuator/prometheus` |
| `spring-boot-starter-actuator-test`, `spring-boot-starter-webmvc-test` | nur für Tests |

Warum WebSocket und EL fehlen, steht in der Doku unter [Minimaler Tomcat](../docs/minimaler-tomcat.md).
EL muss zurück, sobald `spring-boot-starter-validation` dazukommt.

Zwei Plugins sind konfiguriert. `spring-boot-maven-plugin` aktiviert die Layer und liest ihre
Definition aus `src/layers.xml`. `maven-compiler-plugin` trägt `spring-boot-configuration-processor`
als Annotation Processor ein.

## Dockerfile Schritt für Schritt

Das [Dockerfile](Dockerfile) hat zwei Stages.

| Stage | Base Image | Aufgabe |
|---|---|---|
| `build` | `registry.access.redhat.com/ubi10/openjdk-25:${UBI_TAG}` | Maven-Build mit Spring AOT, Layer extrahieren, AOT-Cache trainieren |
| Runtime | `registry.access.redhat.com/ubi10/openjdk-25-runtime:${UBI_TAG}` | nur JRE, keine `RUN`-Befehle |

### Build-Argumente

| Argument | Default | Wirkung |
|---|---|---|
| `UBI_TAG` | `latest` | gemeinsamer Tag für Build- und Runtime-Image, steht vor dem ersten `FROM` |
| `BUILD_CPUS` | `2` | CPU-Zahl, die die JVM beim Maven-Build sieht |

Der AOT-Cache verlangt in Training und Laufzeit exakt denselben JVM-Build. Deshalb teilen sich
beide Images einen Tag. Gepinnt wird mit einem Versions-Tag, etwa `--build-arg UBI_TAG=1.24`.

### Build-Stage

1. `USER root`, `mkdir /build /app`, `chown 185:0`, zurück auf `USER 185`. Das UBI-Build-Image läuft
   als User 185 mit `HOME=/home/default`. `WORKDIR` würde fehlende Verzeichnisse als root anlegen,
   und Maven könnte nicht hineinschreiben.
2. `COPY pom.xml` und `mvn -q dependency:go-offline`. Dieser Layer bleibt gecacht, solange sich die
   `pom.xml` nicht ändert.
3. `COPY src ./src`. Wegen der `.dockerignore` kommen nur `src/main` und `src/layers.xml` an.
4. `mvn -q -Dmaven.test.skip=true compile spring-boot:process-aot package` mit
   `JAVA_TOOL_OPTIONS="-XX:ActiveProcessorCount=${BUILD_CPUS}"`.

| Maßnahme | Begründung |
|---|---|
| Reihenfolge `COPY pom.xml`, `go-offline`, `COPY src`, Build | Eine Code-Änderung lädt keine Dependencies neu. Die Reihenfolge nicht umstellen. |
| `--mount=type=cache,target=/home/default/.m2,uid=185` | Ein Mount auf `/root/.m2` würde nie benutzt. Ohne `uid=185` gehört der Mount root, und Maven kann nicht schreiben. Mit Cache dauert `go-offline` nach einer `pom.xml`-Änderung etwa 2 s statt etwa 47 s. |
| `compile` vor `spring-boot:process-aot` | `process-aot` braucht die kompilierten Klassen. `package` baut danach das JAR mit den AOT-generierten Klassen. |
| `-Dmaven.test.skip=true` statt `-DskipTests` | `-DskipTests` kompiliert die Tests trotzdem, und zwar jedes Mal komplett neu, weil `process-aot` in `target/classes` schreibt. |
| `JAVA_TOOL_OPTIONS` statt `MAVEN_OPTS` | BuildKit kennt kein `--cpus` pro `RUN`. `-XX:ActiveProcessorCount` begrenzt GC-, JIT- und ForkJoin-Threads. `process-aot` forkt eine eigene JVM, die `MAVEN_OPTS` nicht sieht. |
| keine javac-Optionen | javac optimiert praktisch nicht, das macht zur Laufzeit der JIT. Die geprüften Optionen und was der Parent schon setzt, stehen als Kommentar im Dockerfile. |

`docker build --no-cache` verwirft auch die Cache-Mounts, Maven lädt dann alles neu. Normale
Rebuilds und Messungen laufen deshalb ohne `--no-cache`.

### Extraktion der Layer

```dockerfile
RUN JAR=$(ls target/*.jar | grep -v original) && \
    java -Djarmode=tools -jar "$JAR" extract --layers --application-filename app.jar --destination extracted
```

Der Befehl zerlegt das Fat-JAR in die Layer aus `src/layers.xml` unter `/build/extracted/`. Ohne
`--launcher` entsteht `application/app.jar` mit einem `Class-Path`-Manifest auf `lib/*.jar`, und
die App startet mit `java -jar /app/app.jar`. Das ist die Voraussetzung für den AOT-Cache. Mit
`--launcher` lädt der `JarLauncher` die Klassen über einen eigenen Classloader, und diese Klassen
landen nie im Cache.

### Trainingslauf für den AOT-Cache

1. Eine Schleife kopiert die sechs Layer mit `cp -a` nach `/app`, im selben Layout wie später in
   der Runtime-Stage. `cp -a` und `COPY` erhalten die mtime der JARs.
2. Ein Trainingslauf startet die App einmal:

```dockerfile
RUN java -XX:AOTCacheOutput=/app/app.aot \
         -XX:+UseSerialGC \
         -XX:+UseCompactObjectHeaders \
         -Dspring.aot.enabled=true \
         -Dspring.context.exit=onRefresh \
         -jar /app/app.jar
```

`spring.context.exit=onRefresh` beendet die App direkt nach dem Context-Refresh. Tomcat nimmt keine
Requests an, und der Build braucht weder Netzwerk noch ConfigMap. Der Lauf endet mit Exit 0, ein
Fehler bricht den Build ab.

Der Cache gilt nur, wenn Classpath, JVM-Build und die Flags `-XX:+UseSerialGC` und
`-XX:+UseCompactObjectHeaders` zur Laufzeit gleich sind. Passt etwas nicht, startet die App ohne
Zeitgewinn und schreibt eine `[aot]`-Warnung ins Log. Die Messwerte und die Prüfbefehle stehen in der
Doku unter [JDK-AOT-Cache](../docs/docker-image.md#jdk-aot-cache).

### Runtime-Stage

1. `FROM ubi10/openjdk-25-runtime:${UBI_TAG}` und die OCI-Labels (`title`, `description`, `version`,
   `vendor`, `source`, `licenses`, `base.name`).
2. Ein `COPY --from=build --chown=185:185` pro Layer, seltenste Änderung zuerst, danach `app.aot`.
3. `USER 185`, `EXPOSE 8080 8081`, `ENV JAVA_TOOL_OPTIONS=...` und der `ENTRYPOINT`.

| Maßnahme | Begründung |
|---|---|
| `USER 185`, `COPY --chown=185:185` | UBI-Standarduser, kein root. In Kubernetes passen dazu `runAsUser: 185` und `fsGroup: 185`. Der Prozess läuft mit GID 0 (`uid=185 gid=0 groups=0,185`). |
| keine `RUN`-Befehle | Das Image enthält nur, was die Build-Stage liefert. |
| ein `COPY` pro Layer | Bei einer Code-Änderung baut und überträgt Docker nur den Layer `application`. |
| `EXPOSE 8080 8081` | App und Actuator (`management.server.port`). |
| `ENTRYPOINT` in Exec-Form, kein Startskript | `java` ist PID 1 und bekommt SIGTERM direkt. Das braucht der Graceful Shutdown. |
| OCI-Labels | `org.opencontainers.image.version` steht auf `0.0.1-SNAPSHOT` und muss synchron zur `pom.xml` bleiben. |

Der Cache ist ca. 56 MiB groß, das Image wächst entsprechend. Nach einem Update der Base-Images
müssen beide Images neu gezogen werden, sonst passt der JVM-Build nicht mehr zum Cache.

## .dockerignore

Die [.dockerignore](.dockerignore) ist eine Allowlist. Sie schließt mit `*` alles aus und gibt nur
`pom.xml`, `src/main/` und `src/layers.xml` frei. `src/test` bleibt draußen, weil der Build die
Tests mit `-Dmaven.test.skip=true` überspringt. Eine Änderung an einem Test macht den Layer
`COPY src` deshalb nicht ungültig und erzwingt keinen neuen Maven-Build mit Trainingslauf. `target/`
bleibt ebenfalls draußen.

## src/layers.xml

[src/layers.xml](src/layers.xml) ersetzt die Standard-Layer von Spring Boot. Die `pom.xml` aktiviert
die Datei über `<layers><configuration>`.

| Layer | Inhalt | Regel in `layers.xml` |
|---|---|---|
| `dependencies` | Release-Libraries wie Spring, Tomcat und Jackson | alle übrigen Dependencies |
| `observability-dependencies` | Micrometer, Prometheus, HdrHistogram, LatencyUtils | `io.micrometer:*`, `io.prometheus:*`, `org.hdrhistogram:*`, `org.latencyutils:*` |
| `spring-boot-loader` | Klassen unter `org/springframework/boot/loader/` | bleibt ohne `--launcher` leer, der `COPY` bleibt trotzdem stehen |
| `snapshot-dependencies` | `*-SNAPSHOT`-Libraries | `*:*:*SNAPSHOT` |
| `application-resources` | `application*.properties`, `application*.yml`, `application*.yaml`, `static/`, `templates/`, `META-INF/resources/` | Ressourcen aus dem eigenen Projekt |
| `application` | `app.jar` mit App-Code und AOT-generierten Klassen, dazu Module desselben Projekts | alles Übrige aus der Anwendung, `includeModuleDependencies` |

Spring Boot prüft die `<into>`-Regeln von oben nach unten, und die erste passende Regel gewinnt. Ein
`<into>` ohne `<include>` nimmt alles Übrige auf. `<layerOrder>` legt die Reihenfolge fest, seltenste
Änderung zuerst. Eine Änderung an `index.html` oder an der `application.properties` erneuert damit
nur die Layer ab `application-resources`, die Library-Layer bleiben gecacht.

Ein neuer Layer gehört gleichzeitig in `layers.xml`, in die Kopierschleife vor dem Trainingslauf
und zu den `COPY`-Befehlen der Runtime-Stage.

## JVM-Einstellungen

Die JVM-Flags kommen aus drei Quellen.

| Ort | Flags | Warum dort |
|---|---|---|
| `ENTRYPOINT` im Dockerfile | `-XX:AOTCache=/app/app.aot`, `-Dspring.aot.enabled=true`, `-XX:+UseSerialGC`, `-XX:+UseCompactObjectHeaders` | Diese Flags gehören zum Image und müssen zum Trainingslauf passen. Auch ein nacktes `docker run` nutzt so den Cache. |
| `ENV JAVA_TOOL_OPTIONS` im Dockerfile | `-Xms64m -Xmx128m -Xss512k -XX:MaxMetaspaceSize=64m -XX:ReservedCodeCacheSize=48m -XX:MaxDirectMemorySize=32m -XX:-UsePerfData -XX:ActiveProcessorCount=1 -XX:TieredStopAtLevel=1 -XX:+ExitOnOutOfMemoryError` | Default für ein nacktes `docker run` |
| `javaOpts` im Chart, `JAVA_TOOL_OPTIONS` in `manifests/deployment.yaml` | dieselben Werte wie das Image-ENV, ohne GC-, Header- und AOT-Flags | Heap, Metaspace und CPU-Zahl müssen zu den Ressourcen des Pods passen. |

Helm, die Manifeste und Compose ersetzen `JAVA_TOOL_OPTIONS` komplett. Dort muss also immer der
vollständige Satz stehen.

GC- und Header-Flags stehen nur im `ENTRYPOINT`, nie in `JAVA_TOOL_OPTIONS`. Wer den GC wechseln
will, ändert Trainingslauf und `ENTRYPOINT` im Dockerfile. Steht in `javaOpts` `-XX:+UseG1GC` und im
`ENTRYPOINT` `-XX:+UseSerialGC`, startet die JVM nicht (`Multiple garbage collectors selected`).

Was jedes Flag bewirkt, steht in der Doku unter [JVM-Flags](../docs/jvm-flags.md),
die Wahl des GC unter [Garbage-Collector-Guide](../docs/garbage-collector.md).

## Build

Lokal aus dem Hauptverzeichnis des Repos:

```bash
docker build -t wlanboy/helloworld:latest service/

# Base-Image pinnen und mehr CPUs für den Maven-Build
docker build --build-arg UBI_TAG=1.24 --build-arg BUILD_CPUS=4 -t wlanboy/helloworld:latest service/
```

Ohne Docker baut und testet der Maven Wrapper das JAR. Er braucht ein lokales JDK 25:

```bash
cd service
./mvnw package
./mvnw dependency:tree -Dincludes=org.apache.tomcat.embed:*
```

Den Cache im fertigen Image prüft dieser Befehl:

```bash
docker run --rm --entrypoint java wlanboy/helloworld:latest \
  -XX:AOTCache=/app/app.aot -XX:+UseSerialGC -XX:+UseCompactObjectHeaders -Xlog:aot=info -version \
  | grep "Opened AOT cache"
```

Weitere Wege zum Image:

| Weg | Was passiert |
|---|---|
| [.github/workflows/dockerpublish.yml](../.github/workflows/dockerpublish.yml) | baut bei Tags `v*` oder per `workflow_dispatch` das Image mit `--build-arg REVISION=<Commit-SHA>` und pusht es nach Docker Hub. Aus dem Git-Tag `v1.2.3` wird der Image-Tag `1.2.3`, dazu kommt immer `latest` |
| [.github/workflows/maven.yml](../.github/workflows/maven.yml) | führt bei Push und Pull Request auf `main` `./mvnw -B verify` aus. Hier laufen die Tests, die der Docker-Build überspringt |
| [update.sh](../update.sh) | baut das Image, pusht es nach `registry.gmk.lan` (mit `--local` nach `localhost:5001`) und rollt `chart-hpa/` per Helm aus |
| [tekton/](../tekton/readme.md) | baut das Image im Cluster mit BuildKit und pusht es |
