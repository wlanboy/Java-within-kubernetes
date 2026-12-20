# Server-/Tomcat-Konfiguration (ConfigMap)

[manifests/configmap.yaml](../manifests/configmap.yaml) bzw. `config` in den Helm-Values. Die Datei
wird nach `/config/` gemountet und über `SPRING_CONFIG_ADDITIONAL_LOCATION=optional:file:/config/`
geladen. `additional-location` ergänzt die eingebaute `application.properties`, statt sie zu
ersetzen (anders als `spring.config.location`).

| Property | Wert | Begründung |
|---|---|---|
| `server.http2.enabled` | `true` | Erlaubt h2c (HTTP/2 ohne TLS) für Clients, die direkt auf den Pod gehen. Hinter Istio hat es keine Wirkung: Der Service-Port heißt `http`, Envoy spricht deshalb HTTP/1.1 zur App. Für HTTP/2 zwischen Envoy und App müsste der Port `http2` heißen oder `appProtocol: h2c` haben. |
| `server.tomcat.max-connections` | `512` (Default 8192) | Mit Virtual Threads die eigentliche Grenze für gleichzeitige Requests. 8192 offene Verbindungen sind für einen 1-Core-Pod mit 320Mi hinter Istio (Envoy poolt selbst Verbindungen) viel zu viel und nur OOM-Risiko. |
| `server.tomcat.accept-count` | `100` | Warteschlange im Kernel, wenn `max-connections` erreicht ist. Kurze Lastspitzen warten, statt abgelehnt zu werden. |
| `server.tomcat.processor-cache` | `200` (= Default) | Zahl der `Processor`-Objekte, die Tomcat zur Wiederverwendung behält. Laufen mehr als 200 Requests gleichzeitig (möglich bis `max-connections`=512), erzeugt Tomcat die zusätzlichen neu und wirft sie danach weg. Bei dieser App kommt das kaum vor. Wer dauerhaft mehr parallele Requests erwartet, setzt den Wert auf `max-connections`. |
| `server.tomcat.connection-timeout` | `5s` (Default 20s) | Wie lange Tomcat nach dem Verbindungsaufbau auf die Request-Zeile wartet. Kurz, damit halb offene Verbindungen den Shutdown nicht verzögern. |
| `server.tomcat.keep-alive-timeout` | `15s` | Inaktive Keep-Alive-Verbindungen schließt Tomcat nach 15 s. Hält die Zahl offener Sockets unter `max-connections` klein. |
| `server.tomcat.max-keep-alive-requests` | `50` (Default 100) | Nach 50 Requests schließt Tomcat die Verbindung, der Client baut sie neu auf. So bleibt eine lang gehaltene Verbindung nicht dauerhaft an einem Pod hängen, und neue Pods bekommen nach einem Scale-up schneller Traffic. |
| `server.forward-headers-strategy` | `framework` | Envoy terminiert TLS und proxyt. Spring wertet die `X-Forwarded-*`-Header aus, damit Client-IP, Schema und Host in Logs und generierten URLs stimmen. |
| `server.tomcat.mbeanregistry.enabled` | `false` | Keine JMX-Registrierung der Tomcat-MBeans. Metriken laufen über Actuator/Prometheus. |
| `management.endpoint.health.show-details` | `never` (= Default) | Explizit gesetzt, damit keine internen Details (DB-Status, Disk-Space) sichtbar werden, falls der Endpoint doch erreichbar ist. |
| `management.metrics.tags.application` | `hello-world` | Taggt alle Metriken mit dem App-Namen, damit sich mehrere Deployments in Prometheus/Grafana unterscheiden lassen. |

`server.tomcat.threads.max` und `threads.min-spare` fehlen absichtlich. Mit Virtual Threads
nutzt Tomcat keinen Worker-Pool, beide Werte wären wirkungslos.

Zurück zur [Übersicht](../readme.md).
