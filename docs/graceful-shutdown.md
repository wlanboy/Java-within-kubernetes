# Graceful Shutdown & Istio

- Graceful Shutdown ist seit Spring Boot 3.4 Default (`server.shutdown=graceful`,
  `spring.lifecycle.timeout-per-shutdown-phase=30s`), die ConfigMap setzt dafür nichts. Tomcat
  bearbeitet laufende Requests bis zu 30 s zu Ende, statt sie abzubrechen.
- `terminationGracePeriodSeconds: 45` ergibt sich aus 10 s `preStop`, 30 s Spring und 5 s Puffer.
  Das Chart rechnet den Wert aus `shutdown.preStopSeconds`, `shutdown.appSeconds` und
  `shutdown.bufferSeconds`. Wer den Spring-Timeout ändert, zieht `shutdown.appSeconds` mit.
- `preStop` wartet 10 s, bevor Kubernetes SIGTERM schickt. In der Zeit entfernt Istio den Pod
  aus dem Envoy-Routing, und es kommen keine neuen Requests mehr an. Das vermeidet vereinzelte
  503 bei Rolling Updates. Umgesetzt als native Sleep-Action (`lifecycle.preStop.sleep.seconds`,
  GA seit Kubernetes 1.34). Der Kubelet wartet selbst, im Container läuft kein Prozess, und das
  Image braucht keine Shell.
- `sidecar.istio.io/nativeSidecar: "true"`: Istio injiziert `istio-proxy` als initContainer mit
  `restartPolicy: Always`. Kubernetes startet ihn vor dem App-Container und beendet ihn erst
  danach. Ohne das kann die App beim Start Requests senden, bevor Envoy bereit ist, und beim
  Shutdown ist Envoy eventuell schon weg. Im kind-Cluster geprüft: `init: istio-proxy restartPolicy=Always`.
- `proxy.istio.io/config: '{"holdApplicationUntilProxyStarts": true}'`: Fallback für
  Istio-Versionen ohne native Sidecars. Mit nativem Sidecar schadet es nicht.

Zurück zur [Übersicht](../readme.md).
