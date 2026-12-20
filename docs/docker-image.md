# Docker-Image

[service/Dockerfile](../service/Dockerfile) hat zwei Stages:

| Stage | Base Image | Aufgabe |
|---|---|---|
| `build` | `registry.access.redhat.com/ubi10/openjdk-25:${UBI_TAG}` | Maven-Build mit Spring AOT, Layer extrahieren, AOT-Cache trainieren |
| Runtime | `registry.access.redhat.com/ubi10/openjdk-25-runtime:${UBI_TAG}` | nur JRE, keine `RUN`-Befehle |

Die Voraussetzung in der [pom.xml](../service/pom.xml) sind `<java.version>25</java.version>` und
`<start-class>com.example.helloworld.HelloworldApplication</start-class>`. Jeden Schritt des
Dockerfiles, die Build-Argumente, die Layer aus `src/layers.xml` und die Runtime-Stage erklärt
[service/service.md](../service/service.md). Hier stehen nur Spring AOT und der JDK-AOT-Cache, weil
die JVM-Flags weiter unten auf beide verweisen.

## Spring AOT

`spring-boot:process-aot` erzeugt beim Build Java-Code für die Bean-Definitionen. Zur Laufzeit
(`-Dspring.aot.enabled=true`) entfallen Classpath-Scanning, das Auswerten der
`@Conditional`-Annotationen und ein großer Teil der Reflection.

Der Haken: `process-aot` wertet die Bedingungen schon beim Build aus. Alles, was Beans an- oder
abschaltet, muss deshalb in der eingebauten `application.properties` stehen. Siehe
[Build-Zeit-Properties](./build-properties.md).

## JDK-AOT-Cache

Spring AOT und der JDK-AOT-Cache sind zwei verschiedene Dinge und ergänzen sich:

- **Spring AOT** ersetzt Reflection und das Auswerten der Bean-Definitionen durch generierten Code.
- **JDK-AOT-Cache** (JEP 483, 514, 515, Nachfolger von AppCDS) speichert die beim Start
  geladenen und gelinkten Klassen samt JIT-Profilen in einer Datei. Beim nächsten Start mappt
  die JVM die Datei, statt die Klassen erneut zu laden, zu verifizieren und zu linken.

Ablauf im Dockerfile:

1. Die Layer nach `/app` zusammenführen, im selben Layout wie in der Runtime-Stage. `cp -a` und
   `COPY` erhalten die mtime der JARs.
2. Trainingslauf in der Build-Stage:
   `java -XX:AOTCacheOutput=/app/app.aot -XX:+UseSerialGC -XX:+UseCompactObjectHeaders -Dspring.aot.enabled=true -Dspring.context.exit=onRefresh -jar /app/app.jar`.
   `onRefresh` beendet die App direkt nach dem Context-Refresh. Der Build braucht dafür weder
   Netzwerk noch ConfigMap.
3. `app.aot` in die Runtime-Stage kopieren, Start mit `-XX:AOTCache=/app/app.aot`.

Gemessen beim Umbau (Temurin, `docker run --cpus=1 -m 512m`, je 3 Läufe):

| | Spring-Startzeit | Prozess bis „Started“ |
|---|---|---|
| ohne AOT-Cache | 1,73–1,85 s | 2,01–2,12 s |
| mit AOT-Cache | 0,89–0,92 s | 1,06–1,22 s |

Mit dem heutigen Image (UBI, `docker run --cpus 1 -m 256m --read-only`, Flags wie im Chart,
2026-11-08): 0,72–0,84 s, Prozess bis „Started“ 0,85–1,03 s.

Der Cache ist ca. 56 MiB groß, das Image wächst entsprechend.

Damit die JVM den Cache benutzt, müssen drei Dinge passen:

- **Classpath.** Pfade, Größen und mtimes der JARs müssen im Training und zur Laufzeit gleich sein.
- **JVM-Build.** Build- und Runtime-Image brauchen exakt denselben JVM-Build (z. B. beide 25.0.5+8).
  Nach Base-Image-Updates beide `:latest`-Tags neu ziehen.
- **Flags.** GC (`-XX:+UseSerialGC`) und `-XX:+UseCompactObjectHeaders` müssen im Training, im
  ENTRYPOINT und in `JAVA_TOOL_OPTIONS` gleich sein.

Passt etwas nicht, startet die App trotzdem, nur ohne Zeitgewinn. Im Log steht dann z. B.:

```
[warning][aot] Unable to use AOT cache.
The AOT cache's UseCompactObjectHeaders setting (enabled) does not equal the current UseCompactObjectHeaders setting (disabled).
```

Nach Änderungen an diesen Flags also nach dem Deploy im Log nach `[aot]`-Warnungen suchen. Die
Meldungen `Skipping ...: Unlinked class not supported` beim **Build** sind normal.

Prüfen, ob der Cache greift:

```bash
docker run --rm --entrypoint java wlanboy/helloworld:latest \
  -XX:AOTCache=/app/app.aot -XX:+UseSerialGC -XX:+UseCompactObjectHeaders -Xlog:aot=info -version \
  | grep "Opened AOT cache"

# Anteil der Klassen aus dem Cache
docker run --rm -e JAVA_TOOL_OPTIONS="-Xlog:class+load=info:file=/tmp/cl.txt -Dspring.context.exit=onRefresh" \
  --entrypoint sh wlanboy/helloworld:latest -c \
  'java -XX:AOTCache=/app/app.aot -Dspring.aot.enabled=true -XX:+UseSerialGC -XX:+UseCompactObjectHeaders -jar /app/app.jar >/dev/null; \
   echo "$(grep -c "shared objects file" /tmp/cl.txt) von $(wc -l < /tmp/cl.txt)"'
```

Mit `spring.context.exit=onRefresh` kommen 7505 von 7689 Klassen (98 %) aus dem Cache. Ohne das
Flag zählen auch die Klassen mit, die erst der erste Request lädt, dann sinkt der Anteil
(gemessen 7511 von 8749). Ein Cache unter 1 MB ist leer.

Zwei Einschränkungen:

- Mit `TieredStopAtLevel=1` (nur C1) nützen die JIT-Profile im Cache wenig. Der Gewinn kommt
  dann aus Klassenladen und Linking.
- Nicht mit ZGC unter JDK 25. Der Cache archiviert dann keine Heap-Objekte (erst ab JDK 26,
  JEP 516), es fehlen Lambdas, Proxies und der Modul-Graph.

## Runtime-Stage und Verteilung der Flags

Die Runtime-Stage läuft als UID 185 ohne `RUN`-Befehle und startet `java` per `ENTRYPOINT` in
Exec-Form als PID 1. Der `ENTRYPOINT` enthält nur die Flags, die zum Image und zum Trainingslauf
gehören. Heap, Metaspace und CPU-Zahl kommen aus `JAVA_TOOL_OPTIONS`. Details stehen in
[service.md](../service/service.md#runtime-stage), die Verteilung der Flags auf `ENTRYPOINT`,
Image-ENV und `javaOpts` unter [JVM-Einstellungen](../service/service.md#jvm-einstellungen).

Zurück zur [Übersicht](../readme.md).
