# Build-Zeit-Properties (`application.properties`)

Diese Properties stehen in [service/src/main/resources/application.properties](../service/src/main/resources/application.properties),
nicht in der ConfigMap. `spring-boot:process-aot` wertet die zugehörigen `@Conditional`-Annotationen
beim Build aus und schreibt das Ergebnis als Bean-Definition fest. Zur Laufzeit gesetzt wären sie
wirkungslos.

| Property | Wert | Begründung |
|---|---|---|
| `management.server.port` | `8081` | Actuator auf eigenem Port. Kommt der Wert erst zur Laufzeit, läuft Actuator still auf `server.port` (8080). Deshalb steht er nicht in der ConfigMap. |
| `management.endpoints.web.exposure.include` | `health,info,prometheus` | Nur die Endpunkte, die Probes und Prometheus brauchen. |
| `spring.threads.virtual.enabled` | `true` | Jeder Request läuft auf einem eigenen Virtual Thread statt auf einem Thread aus dem Tomcat-Worker-Pool. Blockierendes I/O belegt dann keinen Plattform-Thread. Das Pinning-Problem bei `synchronized` ist seit JDK 24 behoben (JEP 491). |

Werte, die nur in eine Bean injiziert werden (Timeouts, Größen, URLs), dürfen weiter aus der
ConfigMap kommen. Darum steht der Rest unten.

Zurück zur [Übersicht](../readme.md).
